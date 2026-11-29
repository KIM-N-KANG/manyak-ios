import ManyakAnalytics
import ManyakCommon
import Observation

public enum StudioIntent: Sendable {
    /// 화면이 보였습니다. 숨김에서 보임으로 바뀔 때만 목록을 다시 읽고 주기 조회를 시작합니다.
    case appeared
    case disappeared
    /// 앱이 앞에 오거나 뒤로 갔습니다. 화면이 스택 아래로 가려진 것과 구분합니다.
    case foregroundChanged(isActive: Bool)
    /// 알림함, 푸시와 제작 흐름 종료가 제작 탭 루트로 돌아왔습니다. 보이는지와 관계없이 바로 다시 읽습니다.
    case refreshRequested
    case retry
    case pullToRefresh
    case createTapped
    case resumeTapped(CreationDraftSummary)
    case storyTapped(storyId: String, position: Int)
    case completedStoryTapped(storyId: String)
    case submissionEditTapped(StorySubmission)
}

public enum StudioEvent: Sendable {
    case visibilityChanged(Bool)
    case foregroundChanged(Bool)
    case draftsLoaded([CreationDraftSummary])
    case completionsLoaded([CompletionRequestSummary])
    case submissionsLoaded([StorySubmission]?)
    case storiesLoadStarted
    case storiesLoaded([StudioStory])
    case storiesFailed
    case refreshFinished
}

public enum StudioEffect: Equatable, Sendable {
    case openCreate
    case resume(CreationDraftSummary)
    case openStory(storyId: String)
    case openSubmission(submissionId: String)
    case showMessage(StudioMessage)
}

public enum StudioMessage: Equatable, Sendable {
    case draftLimit
    case refreshFailed
    case completionFailed(CompletionFailure)
}

public struct StudioState: Equatable, Sendable {
    public internal(set) var drafts: [CreationDraftSummary] = []
    public internal(set) var completions: [CompletionRequestSummary] = []
    public internal(set) var submissions: [StorySubmission] = []
    public internal(set) var stories: [StudioStory] = []
    var draftsReady = false
    var submissionsReady = false
    var storiesLoaded = false
    var isLoading = false
    var loadFailed = false
    /// 첫 조회나 새로고침이 끝난 횟수입니다. 당겨서 새로고침 표시자는 이 값이 오를 때까지 둡니다.
    var refreshCompletions = 0
    var isVisible = false
    var isForeground = true

    /// 내 스토리, 서버 초안과 제출본을 한 골격으로 준비하는 동안입니다.
    var isListLoading: Bool { isLoading || !draftsReady || !submissionsReady }

    var hasProgressCards: Bool { !drafts.isEmpty || !completions.isEmpty || !submissions.isEmpty }

    /// 기기 진행이 있으면 서버 목록 오류에도 두고, 기기 진행이 없는 첫 조회와 오류에는 숨깁니다.
    var showsCreateButton: Bool { hasProgressCards || (!isListLoading && !loadFailed) }

    /// "진행 중" 구역입니다. 첫 조회가 끝나기 전에는 초안과 제출본을 숨깁니다.
    var progressCount: Int { isListLoading ? 0 : drafts.count + submissions.count }

    /// "내 스토리" 구역입니다. 완성 중 카드를 세어 두면 완성 스토리로 바뀔 때 개수가 그대로입니다.
    var storyCount: Int { completions.count + (isListLoading ? 0 : stories.count) }

    var content: StudioContent {
        if isListLoading && completions.isEmpty { return .loading }
        if hasProgressCards { return .list }
        if isLoading { return .loading }
        if loadFailed { return .failed }
        if stories.isEmpty { return .empty }
        return .list
    }

    var needsPolling: Bool {
        completions.contains { $0.status == .completing } || submissions.contains { $0.status == .pending }
    }
}

enum StudioContent: Equatable {
    case loading
    case failed
    case empty
    case list
}

/// 제작 탭 루트의 Store입니다. 만들던 스토리, 검수 제출본, 완성 요청과 내 스토리를 한 목록으로 둡니다.
@MainActor
public final class StudioStore: MviStore<StudioIntent, StudioEvent, StudioState, StudioEffect> {
    /// 서버 초안 상한과 같은 값입니다. 이어서 만들기는 막지 않습니다.
    static let draftLimit = 5
    static let pollInterval = Duration.seconds(5)

    private enum Work: Hashable {
        case progress
        case submissions
        case stories
        case changes
        case poll
        case reconcile(String)
    }

    private let lists: any StudioLists
    private let progress: any CreationProgressAccess
    private let analytics: any AnalyticsTracking
    private let clock: any AppClock
    private var hasTrackedView = false
    private var shownBanners: Set<String> = []
    /// 완성 스토리가 아직 내 스토리에 없을 때 요청마다 한 번만 목록을 다시 읽습니다.
    private var reloadedForRequests: Set<String> = []
    /// 지우기를 요청한 완성 요청입니다. 목록을 다시 읽기 전의 상태로 같은 요청을 두 번 지우지 않습니다.
    private var deletingRequests: Set<String> = []

    public init(
        lists: any StudioLists,
        progress: any CreationProgressAccess,
        analytics: any AnalyticsTracking,
        clock: any AppClock
    ) {
        self.lists = lists
        self.progress = progress
        self.analytics = analytics
        self.clock = clock
        super.init(initialState: StudioState())
    }

    public override func handle(_ intent: StudioIntent) async {
        switch intent {
        case .appeared:
            await appeared()
        case .disappeared:
            dispatch(.visibilityChanged(false))
            cancel(Work.poll)
        case .foregroundChanged(let isActive):
            await foregroundChanged(isActive)
        case .refreshRequested:
            await awaitDispatchedEvents()
            reloadAll(stories: state.storiesLoaded ? .silent : .blocking)
        case .retry:
            reloadAll(stories: .blocking)
        case .pullToRefresh:
            reloadAll(stories: .refresh)
        case .createTapped:
            analytics.track(.studioCreateButtonClicked)
            await awaitDispatchedEvents()
            emit(state.drafts.count >= Self.draftLimit ? .showMessage(.draftLimit) : .openCreate)
        case .resumeTapped(let draft):
            if let stage = draft.analyticsStage { analytics.track(.continueBannerClicked(stage: stage)) }
            emit(.resume(draft))
        case .storyTapped(let storyId, let position):
            analytics.track(.studioStoryCardClicked(storyId: storyId, position: position))
            emit(.openStory(storyId: storyId))
        case .completedStoryTapped(let storyId):
            emit(.openStory(storyId: storyId))
        case .submissionEditTapped(let submission):
            analytics.track(.submissionCardClicked(submission, action: "edit"))
            emit(.openSubmission(submissionId: submission.id))
        }
    }

    public override nonisolated static func reduce(_ state: StudioState, _ event: StudioEvent) -> StudioState {
        var state = state
        switch event {
        case .visibilityChanged(let visible):
            state.isVisible = visible
        case .foregroundChanged(let active):
            state.isForeground = active
        case .draftsLoaded(let drafts):
            state.drafts = drafts
            state.draftsReady = true
        case .completionsLoaded(let completions):
            state.completions = completions
        case .submissionsLoaded(let submissions):
            // 조회 실패는 제출 카드만 숨기고 내 스토리는 그대로 둡니다.
            state.submissions = submissions ?? []
            state.submissionsReady = true
        case .storiesLoadStarted:
            state.isLoading = true
            state.loadFailed = false
        case .storiesLoaded(let stories):
            state.stories = stories
            state.storiesLoaded = true
            state.isLoading = false
            state.loadFailed = false
            state.refreshCompletions += 1
        case .storiesFailed:
            state.stories = []
            state.storiesLoaded = false
            state.isLoading = false
            state.loadFailed = true
            state.refreshCompletions += 1
        case .refreshFinished:
            state.refreshCompletions += 1
        }
        return state
    }

    private func appeared() async {
        await awaitDispatchedEvents()
        guard !state.isVisible else { return }
        dispatch(.visibilityChanged(true))
        if !hasTrackedView {
            hasTrackedView = true
            analytics.track(.studioViewed)
        }
        observeChanges()
        reloadAll(stories: state.storiesLoaded ? .silent : .blocking)
        startPolling()
    }

    /// 앞으로 돌아오면 보이는 동안 완성 요청과 목록을 다시 확인하고 주기 조회를 잇습니다.
    private func foregroundChanged(_ isActive: Bool) async {
        await awaitDispatchedEvents()
        let wasActive = state.isForeground
        dispatch(.foregroundChanged(isActive))
        if !isActive {
            cancel(Work.poll)
        } else if !wasActive, state.isVisible {
            reloadAll(stories: .silent)
            startPolling()
        }
    }

    // MARK: 조회

    private enum StoriesMode {
        /// 첫 조회와 다시 시도입니다. 실패하면 오류 화면입니다.
        case blocking
        /// 화면 복귀처럼 보던 목록을 두고 조용히 맞춥니다. 실패는 알리지 않습니다.
        case silent
        /// 당겨서 새로고침입니다. 실패는 보던 목록을 두고 토스트로 알립니다.
        case refresh
    }

    private func reloadAll(stories mode: StoriesMode) {
        loadProgress(refreshingServer: true)
        loadSubmissions()
        loadStories(mode)
    }

    private func loadProgress(refreshingServer: Bool) {
        let progress = progress
        launch(Work.progress, policy: .restart) { [weak self] output throws(CancellationError) in
            // 완성 요청은 기기 기록이라 서버 초안 목록을 기다리지 않고 먼저 보입니다.
            await output.send(.completionsLoaded(await progress.completionRequests()))
            if refreshingServer {
                async let refreshed: Void = { _ = await progress.refreshDrafts() }()
                async let checked: Void = progress.refreshCompletionRequests()
                _ = await (refreshed, checked)
            }
            if Task.isCancelled { throw CancellationError() }
            await output.send(.completionsLoaded(await progress.completionRequests()))
            await output.send(.draftsLoaded(await progress.drafts()))
            await self?.progressLoaded()
        }
    }

    private func progressLoaded() async {
        await awaitDispatchedEvents()
        trackShownBanners()
        reconcileCompletedRequests()
    }

    private func loadSubmissions() {
        let lists = lists
        launch(Work.submissions, policy: .restart) { output throws(CancellationError) in
            let result = try await lists.submissions()
            await output.send(.submissionsLoaded(try? result.get()))
        }
    }

    private func loadStories(_ mode: StoriesMode) {
        let lists = lists
        let analytics = analytics
        if mode == .blocking { dispatch(.storiesLoadStarted) }
        launch(Work.stories, policy: .restart) { [weak self] output throws(CancellationError) in
            switch try await lists.myStories() {
            case .success(let stories):
                await output.send(.storiesLoaded(stories))
                await self?.storiesLoaded()
            case .failure where mode == .blocking:
                analytics.track(.studioLoadErrorShown)
                await output.send(.storiesFailed)
            case .failure where mode == .refresh:
                await output.send(.refreshFinished)
                await output.emit(.showMessage(.refreshFailed))
            case .failure:
                await output.send(.refreshFinished)
            }
        }
    }

    private func storiesLoaded() async {
        await awaitDispatchedEvents()
        reconcileCompletedRequests()
    }

    // MARK: 변화와 주기 조회

    private func observeChanges() {
        guard !isRunning(Work.changes) else { return }
        let changes = progress.changes()
        launch(Work.changes) { [weak self] _ throws(CancellationError) in
            for await change in changes {
                await self?.apply(change)
            }
        }
    }

    private func apply(_ change: CreationProgressChange) {
        switch change {
        case .recordsChanged:
            loadProgress(refreshingServer: false)
        case .submissionChanged:
            loadSubmissions()
            loadStories(.silent)
        case .completionFailed(let failure):
            loadProgress(refreshingServer: false)
            emit(.showMessage(.completionFailed(failure)))
        }
    }

    /// 화면이 보이고 앱이 앞에 있는 동안 완성 중 카드와 검토 중 제출본을 5초마다 다시 읽습니다.
    private func startPolling() {
        let clock = clock
        launch(Work.poll) { [weak self] _ throws(CancellationError) in
            while true {
                try await clock.sleep(for: Self.pollInterval)
                guard let self, await self.pollTick() else { return }
            }
        }
    }

    /// 계속 조회할 상태면 `true`입니다.
    private func pollTick() async -> Bool {
        await awaitDispatchedEvents()
        guard state.isVisible, state.isForeground else { return false }
        if state.completions.contains(where: { $0.status == .completing }) {
            loadProgress(refreshingServer: true)
        }
        if state.submissions.contains(where: { $0.status == .pending }) {
            loadSubmissions()
        }
        return true
    }

    // MARK: 완성 요청 정리

    /// 완성된 스토리가 내 스토리에 실리면 요청 카드를 지워 같은 스토리를 두 번 보이지 않습니다.
    /// 아직 없으면 요청마다 한 번만 내 스토리를 조용히 다시 읽고 그동안 완성 카드를 둡니다.
    private func reconcileCompletedRequests() {
        guard state.storiesLoaded else { return }
        let storyIds = Set(state.stories.map(\.id))
        for request in state.completions {
            guard case .completed(let storyId, _) = request.status else { continue }
            if storyIds.contains(storyId) {
                guard deletingRequests.insert(request.requestId).inserted else { continue }
                let progress = progress
                launch(Work.reconcile(request.requestId)) { _ throws(CancellationError) in
                    await progress.deleteCompletionRequest(requestId: request.requestId)
                }
            } else if reloadedForRequests.insert(request.requestId).inserted {
                loadStories(.silent)
            }
        }
    }

    private func trackShownBanners() {
        for draft in state.drafts {
            guard let stage = draft.analyticsStage, shownBanners.insert("\(draft.id)/\(stage)").inserted else {
                continue
            }
            analytics.track(.continueBannerShown(stage: stage))
        }
    }
}

extension CreationDraftSummary {
    /// 이어서 만들기 분석의 `stage`입니다. 일반 제작은 보내지 않습니다.
    var analyticsStage: String? {
        switch stage {
        case .keyword: "KEYWORD_DRAFT"
        case .generatingStorylines: "STORYLINE_GENERATION"
        case .storyline, .additionalInfo: "STORY_DRAFT"
        case .general: nil
        }
    }
}
