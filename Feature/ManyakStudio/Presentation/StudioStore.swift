import ManyakAnalytics
import ManyakCommon
import ManyakReport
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
    /// 내 스토리 카드가 절반 넘게 1초 보였습니다. 위치는 내 스토리 안에서 0부터입니다.
    case storyShown(storyId: String, position: Int)
    case completedStoryTapped(storyId: String)
    /// 카드 옵션과 제출본 카드의 수정하기입니다.
    case card(StudioCardIntent)
}

public enum StudioCardIntent: Sendable {
    /// 더보기로 옵션 시트를 엽니다.
    case openOptions(StudioCard)
    case closeOptions
    /// 옵션 시트, 길게 누른 메뉴, 밀어서 나온 동작이나 제출본 카드의 수정하기 버튼에서 항목을 골랐습니다.
    case choose(StudioCard, StudioCardOption)
    /// 알림창을 연 카드를 넘깁니다. 알림창이 닫히며 보내는 취소보다 늦게 처리돼도 그 카드를 지웁니다.
    case confirmDelete(StudioCard)
    case cancelDelete
    case report(StoryReportIntent)
}

public enum StudioEvent: Sendable {
    case visibilityChanged(Bool)
    case foregroundChanged(Bool)
    /// `serverChecked`는 서버 초안 목록을 다시 받아 본 뒤의 카드인지입니다. 첫 골격은 그때까지 둡니다.
    case draftsLoaded([CreationDraftSummary], serverChecked: Bool)
    case completionsLoaded([CompletionRequestSummary])
    case submissionsLoaded([StorySubmission]?)
    case storiesLoadStarted
    case storiesLoaded([StudioStory])
    case storiesFailed
    case refreshFinished
    case card(StudioCardEvent)
}

public enum StudioCardEvent: Sendable {
    case optionsChanged(StudioCard?)
    case deleteConfirmationChanged(StudioCard?)
    case deleteStarted(cardId: String)
    case deleteFinished(StudioCard, removed: Bool)
    case report(StoryReportEvent)
}

public enum StudioEffect: Equatable, Sendable {
    case openCreate
    case resume(CreationDraftSummary)
    case openStory(storyId: String)
    case openSubmission(submissionId: String)
    case editStory(storyId: String)
    case showMessage(StudioMessage)
}

public enum StudioMessage: Equatable, Sendable {
    case draftLimit
    case refreshFailed
    case completionFailed(CompletionFailure)
    case storyDeleted
    case deleteFailed
    case submissionCanceled
    case submissionCancelFailed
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
    /// 옵션 시트를 연 카드입니다. 목록을 다시 받으면 같은 카드의 새 값으로 바꾸고 목록에서 빠졌으면 닫습니다.
    public internal(set) var optionsTarget: StudioCard?
    /// 삭제 확인 알림창을 연 카드입니다. 옵션 시트처럼 목록을 따라갑니다.
    public internal(set) var pendingDelete: StudioCard?
    /// 지우는 중인 카드의 `StudioCard.id`입니다. 그 카드에만 진행 표시와 잠금을 둡니다.
    public internal(set) var deletingCardId: String?
    public internal(set) var report = StoryReportState()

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

    /// 첫 진입 안내의 완성 중 단계를 받을 수 있는 화면입니다. 보이는 동안 완성 중인 요청이 있고,
    /// 카드 옵션 시트, 삭제 확인, 신고 시트가 떠 있지 않을 때입니다. 다른 모달 위에는 안내를 띄울 수 없습니다.
    public var tutorialScreen: CreateTutorialStage? {
        let overlayShown = optionsTarget != nil || pendingDelete != nil || report.isPresented
        let completing = completions.contains { $0.status == .completing }
        return isVisible && isForeground && !overlayShown && completing ? .completing : nil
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

    enum Work: Hashable {
        case progress
        case serverDrafts
        case completionCheck
        case submissions
        case stories
        case changes
        case poll
        case reconcile(String)
        case delete
        /// 제출본 삭제입니다. 도는 동안 제출본 목록 조회를 시작하지 않습니다.
        case deleteSubmission
    }

    let lists: any StudioLists
    let progress: any CreationProgressAccess
    let analytics: any AnalyticsTracking
    let options: StudioOptionServices
    let report: StoryReportController
    private let clock: any AppClock
    private var impressions: AnalyticsImpressions
    /// 간편 제작 첫 진입 안내의 마지막 단계입니다. 완성 요청을 보낸 뒤 이 화면에서 엽니다.
    public let tutorial: CreateTutorialController
    private var hasTrackedView = false
    private var shownBanners: Set<String> = []
    /// 완성 스토리가 아직 내 스토리에 없을 때 요청마다 한 번만 목록을 다시 읽습니다.
    private var reloadedForRequests: Set<String> = []
    /// 지우기를 요청한 완성 요청입니다. 목록을 다시 읽기 전의 상태로 같은 요청을 두 번 지우지 않습니다.
    private var deletingRequests: Set<String> = []
    /// 첫 조회나 다시 시도로 오류 화면을 낼 내 스토리 조회가 진행 중입니다. 이를 대신하는 조용한 조회도 실패하면 오류 화면입니다.
    private var blockingStoriesPending = false
    /// 서버 초안 목록을 한 번이라도 다시 받아 봤습니다. 그 뒤의 카드 읽기는 모두 첫 골격을 걷을 수 있습니다.
    private var hasCheckedServerDrafts = false
    /// 직전에 받은 제출본 ID입니다. 다음 목록에서 빠진 제출본이 있으면 승인됐을 수 있어 내 스토리를 다시 읽습니다.
    var knownSubmissionIds: Set<String>?

    public init(
        lists: any StudioLists,
        progress: any CreationProgressAccess,
        options: StudioOptionServices,
        analytics: any AnalyticsTracking,
        clock: any AppClock,
        tutorial: (any CreateTutorialProgress)? = nil
    ) {
        self.tutorial = CreateTutorialController(progress: tutorial, clock: clock, analytics: analytics)
        self.lists = lists
        self.progress = progress
        self.options = options
        self.analytics = analytics
        self.clock = clock
        impressions = AnalyticsImpressions(clock: clock)
        report = StoryReportController(source: .studio, submitter: options.reports, analytics: analytics)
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
            analytics.track(.continueBannerClicked(stage: draft.analyticsStage))
            emit(.resume(draft))
        case .storyTapped(let storyId, let position):
            analytics.track(.studioStoryCardClicked(storyId: storyId, position: position))
            emit(.openStory(storyId: storyId))
        case .storyShown(let storyId, let position):
            guard impressions.shouldRecord(storyId) else { return }
            analytics.track(.studioStoryCardImpressed(storyId: storyId, position: position))
        case .completedStoryTapped(let storyId):
            emit(.openStory(storyId: storyId))
        case .card(let intent):
            await handleCard(intent)
        }
    }

    public override nonisolated static func reduce(_ state: StudioState, _ event: StudioEvent) -> StudioState {
        var state = state
        switch event {
        case .visibilityChanged(let visible):
            state.isVisible = visible
        case .foregroundChanged(let active):
            state.isForeground = active
        case .draftsLoaded(let drafts, let serverChecked):
            state.drafts = drafts
            if serverChecked { state.draftsReady = true }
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
        case .card(let event):
            state.reduce(event)
            return state
        }
        state.followListedCards()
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

    enum StoriesMode {
        /// 첫 조회와 다시 시도입니다. 실패하면 오류 화면입니다.
        case blocking
        /// 화면 복귀처럼 보던 목록을 두고 조용히 맞춥니다. 실패는 알리지 않습니다.
        case silent
        /// 당겨서 새로고침입니다. 실패는 보던 목록을 두고 토스트로 알립니다.
        case refresh
    }

    private func reloadAll(stories mode: StoriesMode) {
        loadLocalProgress()
        refreshServerDrafts()
        checkCompletions()
        loadSubmissions(policy: .restart)
        loadStories(mode)
    }

    /// 기기 기록과 마지막으로 받은 서버 초안 목록으로 카드를 다시 읽습니다. 서버를 부르지 않습니다.
    func loadLocalProgress() {
        let progress = progress
        let serverChecked = hasCheckedServerDrafts
        launch(Work.progress, policy: .restart) { [weak self] output throws(CancellationError) in
            await output.send(.completionsLoaded(await progress.completionRequests()))
            await output.send(.draftsLoaded(await progress.drafts(), serverChecked: serverChecked))
            await self?.progressLoaded()
        }
    }

    /// 서버 초안 목록을 다시 받습니다. 진행 중이면 그 결과를 함께 씁니다.
    private func refreshServerDrafts() {
        let progress = progress
        launch(Work.serverDrafts) { [weak self] _ throws(CancellationError) in
            await progress.refreshDrafts()
            await self?.serverDraftsRefreshed()
        }
    }

    private func serverDraftsRefreshed() {
        hasCheckedServerDrafts = true
        loadLocalProgress()
    }

    /// 완성 중인 요청의 결과를 서버에 확인하고 카드를 다시 읽습니다.
    private func checkCompletions() {
        let progress = progress
        launch(Work.completionCheck) { [weak self] _ throws(CancellationError) in
            await progress.refreshCompletionRequests()
            await self?.completionsChecked()
        }
    }

    private func completionsChecked() {
        loadLocalProgress()
    }

    private func progressLoaded() async {
        await awaitDispatchedEvents()
        trackShownBanners()
        reconcileCompletedRequests()
    }

    /// - Parameter afterDelete: 제출본 삭제가 끝나며 부릅니다. 삭제가 도는 동안의 다른 조회는 시작하지 않습니다.
    func loadSubmissions(policy: LaunchPolicy, afterDelete: Bool = false) {
        // 삭제 전에 받은 목록이 지운 카드를 되살리지 않게 삭제가 끝난 뒤에만 다시 읽습니다.
        guard afterDelete || !isRunning(Work.deleteSubmission) else { return }
        let lists = lists
        launch(Work.submissions, policy: policy) { [weak self] output throws(CancellationError) in
            let result = try await lists.submissions()
            let submissions = try? result.get()
            if let submissions, !Task.isCancelled { await self?.submissionsReceived(submissions) }
            await output.send(.submissionsLoaded(submissions))
        }
    }

    /// 직전 목록에 있던 제출본이 빠졌으면 승인되어 스토리가 생겼을 수 있으므로 내 스토리를 조용히 다시 읽습니다.
    private func submissionsReceived(_ submissions: [StorySubmission]) {
        let ids = Set(submissions.map(\.id))
        if let known = knownSubmissionIds, !known.isSubset(of: ids) { loadStories(.silent) }
        knownSubmissionIds = ids
    }

    func loadStories(_ requested: StoriesMode) {
        if requested == .blocking {
            blockingStoriesPending = true
            dispatch(.storiesLoadStarted)
        }
        // 오류 화면을 낼 조회를 조용한 조회가 대신하면 그 실패도 오류 화면으로 보여 골격에 머물지 않습니다.
        let mode = blockingStoriesPending ? StoriesMode.blocking : requested
        let lists = lists
        let analytics = analytics
        launch(Work.stories, policy: .restart) { [weak self] output throws(CancellationError) in
            let result = try await lists.myStories()
            await self?.storiesFinished()
            switch result {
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

    private func storiesFinished() {
        blockingStoriesPending = false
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
            loadLocalProgress()
        case .memberChanged:
            reloadAll(stories: state.storiesLoaded ? .silent : .blocking)
        case .submissionChanged:
            loadSubmissions(policy: .restart)
            loadStories(.silent)
        case .completionFailed(let failure):
            loadLocalProgress()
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
        // 이미 도는 확인과 조회는 기다리고 새로 시작하지 않습니다.
        if state.completions.contains(where: { $0.status == .completing }) {
            checkCompletions()
        }
        if state.submissions.contains(where: { $0.status == .pending }) {
            loadSubmissions(policy: .singleFlight)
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
                launch(Work.reconcile(request.requestId)) { [weak self] _ throws(CancellationError) in
                    if await !progress.deleteCompletionRequest(requestId: request.requestId) {
                        await self?.deleteFailed(request.requestId)
                    }
                }
            } else if reloadedForRequests.insert(request.requestId).inserted {
                loadStories(.silent)
            }
        }
    }

    /// 지우지 못한 요청은 다음 정리에서 다시 지웁니다.
    private func deleteFailed(_ requestId: String) {
        deletingRequests.remove(requestId)
    }

    private func trackShownBanners() {
        for draft in state.drafts {
            let stage = draft.analyticsStage
            guard shownBanners.insert("\(draft.id)/\(stage)").inserted else { continue }
            analytics.track(.continueBannerShown(stage: stage))
        }
    }
}

extension CreationDraftSummary {
    /// 이어서 만들기 분석의 `stage`입니다.
    var analyticsStage: String {
        switch stage {
        case .keyword: "KEYWORD_DRAFT"
        case .generatingStorylines: "STORYLINE_GENERATION"
        case .storyline, .additionalInfo: "STORY_DRAFT"
        case .general: "GENERAL_DRAFT"
        }
    }
}
