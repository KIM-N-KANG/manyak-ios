import ManyakAnalytics
import ManyakCommon
import Observation

public enum StoryOnboardingIntent: Sendable {
    /// 화면이 처음 보였습니다. 상세에서 돌아와도 다시 읽지 않습니다.
    case appeared
    case retry
    /// 캐러셀 가운데 카드가 바뀌었습니다. 넘기는 도중 절반을 넘긴 순간에 옵니다.
    case select(index: Int)
    case openStory(index: Int, source: StoryOnboardingDetailSource)
    case startChat
    case create
    case browse
    case login
    /// 로그인과 동의를 마쳤습니다. 로그인 전에 누른 일을 이어 갑니다.
    case signedIn(StoryOnboardingMemberAction)
}

/// 온보딩에서 로그인이 필요한 일입니다.
public enum StoryOnboardingMemberAction: Equatable, Sendable {
    case startChat
    case create
    /// 로그인만 하고 홈으로 갑니다.
    case login
}

public enum StoryOnboardingEvent: Sendable {
    case loadStarted
    case loaded([StorySummary])
    case loadFailed
    case selected(Int)
    case startingChatChanged(Bool)
}

public enum StoryOnboardingEffect: Equatable, Sendable {
    case openStory(storyId: String)
    /// 채팅을 만들었습니다. 앱이 온보딩을 걷으므로 잠금을 풀지 않습니다.
    case chatStarted(storyId: String, chatId: String)
    case openCreate
    case chatStartFailed
    /// 게스트입니다. 앱이 로그인 화면을 띄우고 마치면 같은 값으로 `signedIn`을 보냅니다.
    case loginRequired(StoryOnboardingMemberAction)
    /// 둘러보기나 로그인을 마쳐 홈으로 갑니다.
    case openHome(StoryOnboardingCompletion)
}

public struct StoryOnboardingState: Equatable, Sendable {
    public internal(set) var stories: [StorySummary] = []
    var isLoading = true
    var loadFailed = false
    /// 가운데 카드의 목록 안 순번입니다. 채팅 시작은 이 스토리로 합니다.
    public internal(set) var selectedIndex = 0
    public internal(set) var isStartingChat = false

    public var selectedStory: StoryOnboardingSelection? {
        stories.indices.contains(selectedIndex)
            ? StoryOnboardingSelection(story: stories[selectedIndex], index: selectedIndex) : nil
    }

    var phase: StoryOnboardingPhase {
        if loadFailed { return .failed }
        if isLoading { return .loading }
        return stories.isEmpty ? .empty : .ready
    }
}

public struct StoryOnboardingSelection: Equatable, Sendable {
    public let story: StorySummary
    public let index: Int
}

enum StoryOnboardingPhase: Equatable {
    case loading
    case failed
    case empty
    case ready
}

/// 온보딩의 Store입니다. 인기 오리지널 첫 페이지와 가운데 카드, 채팅 생성 잠금을 둡니다.
///
/// 이번 진입에서 가운데에 1초 넘게 둔 스토리를 모아 노출과 `browsed_count`로 씁니다.
@MainActor
public final class StoryOnboardingStore: MviStore<
    StoryOnboardingIntent, StoryOnboardingEvent, StoryOnboardingState, StoryOnboardingEffect
>
{
    private enum Work: Hashable {
        case load
        case dwell
        case startChat
    }

    /// 넘기며 스쳐 간 카드는 노출이 아닙니다. 가운데에 이만큼 머물러야 본 것으로 셉니다.
    static let dwell = Duration.seconds(1)

    private let stories: any PopularOriginalStories
    private let chats: any ChatStarter
    private let analytics: any AnalyticsTracking
    private let clock: any AppClock
    private let checksMember: @MainActor () -> Bool
    private var hasAppeared = false
    private var browsed: Set<String> = []

    /// - Parameter isMember: 지금 회원인지입니다. 온보딩을 보는 동안 로그인할 수 있어 쓸 때마다 묻습니다.
    public init(
        stories: any PopularOriginalStories,
        chats: any ChatStarter,
        analytics: any AnalyticsTracking,
        clock: any AppClock,
        isMember: @escaping @MainActor () -> Bool
    ) {
        self.stories = stories
        self.chats = chats
        self.analytics = analytics
        self.clock = clock
        checksMember = isMember
        super.init(initialState: StoryOnboardingState())
    }

    var isMember: Bool { checksMember() }

    public override func handle(_ intent: StoryOnboardingIntent) async {
        switch intent {
        case .appeared:
            guard !hasAppeared else { return }
            hasAppeared = true
            analytics.track(.storyOnboardingViewed)
            load()
        case .retry:
            await awaitDispatchedEvents()
            guard state.phase == .failed, !isRunning(Work.load) else { return }
            load()
        case .select(let index):
            await awaitDispatchedEvents()
            guard state.stories.indices.contains(index) else { return }
            dispatch(.selected(index))
            startDwell(story: state.stories[index], index: index)
        case .openStory(let index, let source):
            await awaitDispatchedEvents()
            guard !isStartingChat, state.stories.indices.contains(index) else { return }
            // 상세를 보는 동안은 가운데에 머문 시간이 아닙니다. 돌아오면 화면이 다시 고릅니다.
            cancel(Work.dwell)
            let story = state.stories[index]
            analytics.track(.storyOnboardingDetailClicked(storyId: story.id, position: index, source: source))
            emit(.openStory(storyId: story.id))
        case .startChat, .create, .browse, .login, .signedIn:
            await awaitDispatchedEvents()
            guard !isStartingChat else { return }
            handleLeaving(intent)
        }
    }

    /// 온보딩을 떠나는 버튼과 로그인 뒤 이어 가기입니다.
    private func handleLeaving(_ intent: StoryOnboardingIntent) {
        switch intent {
        case .startChat:
            startChat()
        case .create:
            analytics.track(.storyOnboardingCreateClicked(browsedCount: browsed.count))
            continueAsMember(.create)
        case .browse:
            emit(.openHome(.browse))
        case .login:
            continueAsMember(.login)
        case .signedIn(let action) where isMember:
            perform(action)
        default:
            break
        }
    }

    private func continueAsMember(_ action: StoryOnboardingMemberAction) {
        if isMember {
            perform(action)
        } else {
            emit(.loginRequired(action))
        }
    }

    private func perform(_ action: StoryOnboardingMemberAction) {
        switch action {
        case .startChat: createChat()
        case .create: emit(.openCreate)
        case .login: emit(.openHome(.login))
        }
    }

    public override nonisolated static func reduce(
        _ state: StoryOnboardingState,
        _ event: StoryOnboardingEvent
    ) -> StoryOnboardingState {
        var state = state
        switch event {
        case .loadStarted:
            state.isLoading = true
            state.loadFailed = false
        case .loaded(let stories):
            state.stories = stories
            state.isLoading = false
            state.loadFailed = false
            state.selectedIndex = 0
        case .loadFailed:
            state.isLoading = false
            state.loadFailed = true
        case .selected(let index):
            state.selectedIndex = index
        case .startingChatChanged(let isStarting):
            state.isStartingChat = isStarting
        }
        return state
    }

    private func load() {
        let stories = stories
        let analytics = analytics
        dispatch(.loadStarted)
        launch(Work.load) { output throws(CancellationError) in
            switch try await stories.popularOriginals() {
            case .success(let list):
                await output.send(.loaded(list))
            case .failure:
                analytics.track(.storyOnboardingLoadErrorShown)
                await output.send(.loadFailed)
            }
        }
    }

    /// 가운데 카드가 바뀌면 앞 카드의 기다림을 버리고 새로 기다립니다. 스토리마다 한 번만 셉니다.
    private func startDwell(story: StorySummary, index: Int) {
        let clock = clock
        launch(Work.dwell, policy: .restart) { [weak self] _ throws(CancellationError) in
            try await clock.sleep(for: Self.dwell)
            await self?.recordBrowsed(storyId: story.id, index: index)
        }
    }

    /// 채팅을 만드는 중이면 상세와 직접 만들기로 가지 않습니다. 두 완료가 겹치면 채팅이 하나 더 생깁니다.
    private var isStartingChat: Bool {
        isRunning(Work.startChat) || state.isStartingChat
    }

    private func recordBrowsed(storyId: String, index: Int) {
        guard !Task.isCancelled, browsed.insert(storyId).inserted else { return }
        analytics.track(.storyOnboardingCardImpressed(storyId: storyId, position: index))
    }

    /// 누르기는 여기서 한 번만 셉니다. 로그인 뒤에 이어 가는 생성은 같은 누르기입니다.
    private func startChat() {
        guard let selection = state.selectedStory else { return }
        analytics.track(
            .storyOnboardingChatStartClicked(
                storyId: selection.story.id,
                position: selection.index,
                browsedCount: browsed.count
            )
        )
        continueAsMember(.startChat)
    }

    /// 시작 상황과 페르소나 없이 만들어 서버의 기본값을 씁니다. 실패하면 토스트와 함께 온보딩에 남습니다.
    private func createChat() {
        guard let storyId = state.selectedStory?.story.id else { return }
        let chats = chats
        let analytics = analytics
        let started = launch(Work.startChat) { output throws(CancellationError) in
            switch try await chats.startChat(storyId: storyId, startSettingId: nil, personaId: nil) {
            case .success(let chatId):
                await output.emit(.chatStarted(storyId: storyId, chatId: chatId))
            case .failure:
                analytics.track(.storyOnboardingChatStartErrorShown(storyId: storyId))
                await output.send(.startingChatChanged(false))
                await output.emit(.chatStartFailed)
            }
        }
        if started { dispatch(.startingChatChanged(true)) }
    }
}
