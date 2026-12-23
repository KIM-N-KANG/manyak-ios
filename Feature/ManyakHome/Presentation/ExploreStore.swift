import ManyakAnalytics
import ManyakCommon
import Observation

public enum ExploreIntent: Sendable {
    /// 앱이 정한 탐색 진입 번호입니다. 처음 보이거나 번호가 바뀌면 새로 섞은 첫 페이지를 받습니다.
    case entered(Int)
    case pullToRefresh
    /// 작성자를 차단하거나 해제했습니다. 보던 목록을 비우고 새 순서를 받습니다.
    case authorBlocksChanged
    /// 칸 하나가 보였습니다. 끝 두 줄 앞이면 다음 페이지를 받습니다.
    case itemAppeared(index: Int)
    /// 첫 페이지 실패 화면의 다시 시도입니다.
    case retry
    /// 목록 끝 다시 시도입니다.
    case retryMore
    /// 칸에 다 보이는 스토리를 눌렀습니다. `position`은 이어 붙인 목록의 순번입니다.
    case storyTapped(storyId: String, position: Int)
    /// 칸이 화면에 1초 넘게 절반 이상 보였습니다.
    case storyImpressed(storyId: String, position: Int)
}

public enum ExploreEvent: Sendable {
    /// `resetsList`가 참이면 보던 목록을 버리고 골격부터 다시 보입니다. 당겨서 새로고침은 목록을 둔 채 칸 안에서 바꿉니다.
    case firstPageStarted(resetsList: Bool)
    case firstPageLoaded(StoryPage)
    case firstPageFailed
    case moreStarted
    case moreLoaded(StoryPage)
    case moreFailed
}

public enum ExploreEffect: Equatable, Sendable {
    case openStory(storyId: String)
    /// 당겨서 새로고침이 실패했습니다. 보던 목록은 그대로 둡니다.
    case refreshFailed
}

/// 목록 페이지 요청의 진행입니다. 탐색과 검색 결과가 함께 씁니다.
public enum StoryListLoad: Equatable, Sendable {
    case idle
    case loading
    case failed
}

public struct ExploreState: Equatable, Sendable {
    public internal(set) var items: [StorySummary] = []
    var nextCursor: String?
    /// 첫 페이지를 한 번이라도 받았는지입니다. 받기 전에는 골격이나 실패 화면을 보입니다.
    var hasLoaded = false
    var firstPage = StoryListLoad.idle
    var more = StoryListLoad.idle
    /// 새로 섞은 첫 페이지를 받은 횟수입니다.
    public internal(set) var order = 0
    /// 첫 페이지 요청이 끝난 횟수입니다. 당겨서 새로고침 표시자는 이 값이 오를 때까지 둡니다.
    /// 새로고침을 다른 진입이 다시 시작해 취소해도 그 요청이 끝나면 오릅니다.
    var firstPageCompletions = 0

    /// 끝 두 줄(4칸) 앞에 닿으면 다음 페이지를 받습니다.
    static let prefetchDistance = 4

    var content: ExploreContent {
        if hasLoaded {
            return items.isEmpty ? .empty : .grid
        }
        return firstPage == .failed ? .failed : .loading
    }

    /// 다음 페이지를 받는 동안 목록 끝에 잇는 골격 칸 수입니다. 마지막 줄이 한 칸만 차 있으면 빈 칸부터 채웁니다.
    var trailingSkeletonCount: Int {
        more == .loading ? nextPageSkeletonCount(items.count) : 0
    }

    var canLoadMore: Bool {
        hasLoaded && nextCursor != nil && more == .idle && firstPage != .loading
    }
}

enum ExploreContent: Equatable {
    case loading
    case failed
    case empty
    case grid
}

/// 탐색 탭의 Store입니다. 서버가 섞은 순서와 커서를 메모리에 둡니다.
///
/// 첫 페이지와 다음 페이지는 한 작업 키로 직렬화합니다. 새 순서를 받기 시작하면 받던 다음 페이지를 취소합니다.
@MainActor
public final class ExploreStore: MviStore<ExploreIntent, ExploreEvent, ExploreState, ExploreEffect> {
    private enum Work: Hashable {
        case page
        case authorBlocks
    }

    private let pages: any ExploreStoryPages
    private let authorBlocks: AuthorBlockChanges
    private let analytics: any AnalyticsTracking
    private var handledEntry: Int?
    private var impressions: AnalyticsImpressions

    public init(
        pages: any ExploreStoryPages,
        authorBlocks: AuthorBlockChanges,
        analytics: any AnalyticsTracking,
        clock: any AppClock
    ) {
        self.pages = pages
        self.authorBlocks = authorBlocks
        self.analytics = analytics
        impressions = AnalyticsImpressions(clock: clock)
        super.init(initialState: ExploreState())
    }

    public override func handle(_ intent: ExploreIntent) async {
        switch intent {
        case .entered(let entry):
            guard handledEntry != entry else { return }
            if handledEntry == nil { observeAuthorBlocks() }
            handledEntry = entry
            // 받아 둔 목록이 있으면 새 순서가 올 때까지 그대로 보입니다. 골격으로 바꾸면 탭에 들어올 때마다 화면이 깜빡입니다.
            // 사용자가 새로고침을 한 것이 아니므로 새 순서를 받지 못해도 알리지 않고 보던 목록을 둡니다.
            loadFirstPage(keepsList: state.hasLoaded, reportsFailure: false)
        case .pullToRefresh:
            loadFirstPage(keepsList: true, reportsFailure: true)
        case .retry, .authorBlocksChanged:
            loadFirstPage(keepsList: false, reportsFailure: false)
        case .itemAppeared(let index):
            await awaitDispatchedEvents()
            guard index >= state.items.count - ExploreState.prefetchDistance else { return }
            loadMore()
        case .retryMore:
            await awaitDispatchedEvents()
            guard state.more == .failed else { return }
            loadMore(retrying: true)
        case .storyTapped(let storyId, let position):
            analytics.track(.storyCardClicked(storyId: storyId, position: position, section: .explore))
            emit(.openStory(storyId: storyId))
        case .storyImpressed(let storyId, let position):
            if impressions.shouldRecord(storyId) {
                analytics.track(.storyCardImpressed(storyId: storyId, position: position, section: .explore))
            }
        }
    }

    public override nonisolated static func reduce(_ state: ExploreState, _ event: ExploreEvent) -> ExploreState {
        var state = state
        switch event {
        case .firstPageStarted(let resetsList):
            state.firstPage = .loading
            if resetsList {
                state.items = []
                state.nextCursor = nil
                state.hasLoaded = false
            }
            // 받던 다음 페이지는 취소됐습니다. 새 순서의 첫 페이지 뒤에 다시 받습니다.
            state.more = .idle
        case .firstPageLoaded(let page):
            state.items = removingDuplicateStories(page.items, after: [])
            state.nextCursor = page.nextCursor
            state.hasLoaded = true
            state.firstPage = .idle
            state.order += 1
            state.firstPageCompletions += 1
        case .firstPageFailed:
            state.firstPage = .failed
            state.firstPageCompletions += 1
        case .moreStarted:
            state.more = .loading
        case .moreLoaded(let page):
            state.items += removingDuplicateStories(page.items, after: state.items)
            state.nextCursor = page.nextCursor
            state.more = .idle
        case .moreFailed:
            state.more = .failed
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

    /// - Parameters:
    ///   - keepsList: 받아 둔 목록을 새 순서가 올 때까지 두고, 실패해도 목록을 둡니다.
    ///   - reportsFailure: 실패하면 새로고침 실패를 알립니다. 사용자가 당겨서 새로고침했을 때만 씁니다.
    private func loadFirstPage(keepsList: Bool, reportsFailure: Bool) {
        let pages = pages
        // 탭 진입은 Android처럼 새 순서를 맨 위부터 보입니다. 맨 위로 올리는 것은 순서 번호를 보는 화면이 합니다.
        dispatch(.firstPageStarted(resetsList: !keepsList))
        launch(Work.page, policy: .restart) { output throws(CancellationError) in
            let result = try await pages.explorePage(after: nil)
            switch result {
            case .success(let page):
                await output.send(.firstPageLoaded(page))
            case .failure:
                await output.send(.firstPageFailed)
                if reportsFailure { await output.emit(.refreshFailed) }
            }
        }
    }

    private func loadMore(retrying: Bool = false) {
        guard state.canLoadMore || (retrying && state.more == .failed), let cursor = state.nextCursor else { return }
        let pages = pages
        let started = launch(Work.page) { output throws(CancellationError) in
            switch try await pages.explorePage(after: cursor) {
            case .success(let page): await output.send(.moreLoaded(page))
            case .failure: await output.send(.moreFailed)
            }
        }
        if started { dispatch(.moreStarted) }
    }
}

/// 다음 페이지를 받는 동안 목록 끝에 잇는 골격 칸 수입니다. 두 줄을 온전히 잇고 마지막 줄이 한 칸만 차 있으면 빈 칸부터 채웁니다.
func nextPageSkeletonCount(_ storyCount: Int) -> Int {
    storyCount.isMultiple(of: 2) ? 4 : 5
}

/// 같은 스토리가 두 번 오면 먼저 받은 값을 둡니다.
func removingDuplicateStories(_ incoming: [StorySummary], after existing: [StorySummary]) -> [StorySummary] {
    var seen = Set(existing.map(\.id))
    return incoming.filter { seen.insert($0.id).inserted }
}
