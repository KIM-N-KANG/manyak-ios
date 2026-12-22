import ManyakAnalytics
import ManyakCommon
import Observation

public enum HomeIntent: Sendable {
    /// 화면이 처음 보였습니다. 탭에 돌아와도 다시 읽지 않고 당겨서 새로고침으로만 서버와 맞춥니다.
    case appeared
    case retry
    case pullToRefresh
    /// 작성자를 차단하거나 해제했습니다. 보던 섹션을 비우고 다시 읽습니다.
    case authorBlocksChanged
    case storyTapped(storyId: String, position: Int)
    /// 같은 스토리가 여러 섹션에 있으면 노출은 섹션마다 셉니다.
    case storyImpressed(sectionId: String, storyId: String, position: Int)
}

public enum HomeEvent: Sendable {
    /// 보던 섹션을 비우고 골격부터 다시 보입니다.
    case loadStarted
    case loaded([HomeSection])
    /// 당겨서 새로고침으로 받은 섹션입니다. 받은 섹션은 첫 조회와 같게 두고 가로 줄은 첫 카드로 되돌립니다.
    case refreshed([HomeSection])
    case loadFailed
    case refreshFinished
}

public enum HomeEffect: Equatable, Sendable {
    case openStory(storyId: String)
    /// 당겨서 새로고침이 실패했습니다. 보던 섹션은 그대로 둡니다.
    case refreshFailed
}

public struct HomeState: Equatable, Sendable {
    /// 카드가 있는 섹션만 서버 순서로 둡니다.
    public internal(set) var sections: [HomeSection] = []
    var hasLoaded = false
    var isLoading = false
    var loadFailed = false
    /// 첫 조회나 새로고침이 끝난 횟수입니다. 당겨서 새로고침 표시자는 이 값이 오를 때까지 둡니다.
    var loadCompletions = 0
    /// 당겨서 새로고침으로 섹션을 받은 횟수입니다. 오르면 화면이 모든 가로 줄을 첫 카드로 되돌립니다.
    var refreshes = 0

    var content: HomeContent {
        if hasLoaded { return sections.isEmpty ? .empty : .sections }
        return loadFailed ? .failed : .loading
    }
}

enum HomeContent: Equatable {
    case loading
    case failed
    case empty
    case sections
}

/// 홈 탭의 Store입니다. 섹션 목록을 메모리에 둡니다. 섹션마다 가로 줄의 스크롤 위치는 화면 상태이고, 새로고침으로
/// 섹션을 받으면 `refreshes`를 올려 화면이 첫 카드로 되돌립니다.
@MainActor
public final class HomeStore: MviStore<HomeIntent, HomeEvent, HomeState, HomeEffect> {
    private enum Work: Hashable {
        case load
        case authorBlocks
    }

    private let sections: any HomeSectionsSource
    private let authorBlocks: AuthorBlockChanges
    private let analytics: any AnalyticsTracking
    private var impressions: AnalyticsImpressions
    private var hasAppeared = false

    public init(
        sections: any HomeSectionsSource,
        authorBlocks: AuthorBlockChanges,
        analytics: any AnalyticsTracking,
        clock: any AppClock
    ) {
        self.sections = sections
        self.authorBlocks = authorBlocks
        self.analytics = analytics
        impressions = AnalyticsImpressions(clock: clock)
        super.init(initialState: HomeState())
    }

    public override func handle(_ intent: HomeIntent) async {
        switch intent {
        case .appeared:
            guard !hasAppeared else { return }
            hasAppeared = true
            analytics.track(.storyListViewed)
            observeAuthorBlocks()
            load(isRefresh: false)
        case .authorBlocksChanged:
            load(isRefresh: false)
        case .retry:
            await awaitDispatchedEvents()
            guard state.loadFailed, !isRunning(Work.load) else { return }
            load(isRefresh: false)
        case .pullToRefresh:
            load(isRefresh: true)
        case .storyTapped(let storyId, let position):
            analytics.track(.storyCardClicked(storyId: storyId, position: position, section: .original))
            emit(.openStory(storyId: storyId))
        case .storyImpressed(let sectionId, let storyId, let position):
            if impressions.shouldRecord("\(sectionId)/\(storyId)") {
                analytics.track(.storyCardImpressed(storyId: storyId, position: position, section: .original))
            }
        }
    }

    public override nonisolated static func reduce(_ state: HomeState, _ event: HomeEvent) -> HomeState {
        var state = state
        switch event {
        case .loadStarted:
            state.sections = []
            state.hasLoaded = false
            state.isLoading = true
            state.loadFailed = false
        case .loaded(let sections), .refreshed(let sections):
            state.sections = sections.filter { !$0.stories.isEmpty }
            state.hasLoaded = true
            state.isLoading = false
            state.loadFailed = false
            state.loadCompletions += 1
            if case .refreshed = event { state.refreshes += 1 }
        case .loadFailed:
            state.sections = []
            state.hasLoaded = false
            state.isLoading = false
            state.loadFailed = true
            state.loadCompletions += 1
        case .refreshFinished:
            state.loadCompletions += 1
        }
        return state
    }

    /// 스토리 상세가 덮은 동안에도 받아 돌아왔을 때 차단한 작성자의 카드가 남지 않게 합니다.
    private func observeAuthorBlocks() {
        let changes = authorBlocks.changes()
        launch(Work.authorBlocks) { [weak self] _ throws(CancellationError) in
            for await _ in changes { await self?.send(.authorBlocksChanged) }
        }
    }

    /// 새로고침은 진행 중인 조회를 새로 시작합니다. 새로고침 실패는 보던 섹션과 가로 줄 위치를 두고 토스트로만 알립니다.
    private func load(isRefresh: Bool) {
        let sections = sections
        let analytics = analytics
        if !isRefresh { dispatch(.loadStarted) }
        launch(Work.load, policy: .restart) { output throws(CancellationError) in
            switch try await sections.homeSections() {
            case .success(let list):
                await output.send(isRefresh ? .refreshed(list) : .loaded(list))
            case .failure where isRefresh:
                await output.send(.refreshFinished)
                await output.emit(.refreshFailed)
            case .failure:
                analytics.track(.storyListLoadErrorShown)
                await output.send(.loadFailed)
            }
        }
    }
}
