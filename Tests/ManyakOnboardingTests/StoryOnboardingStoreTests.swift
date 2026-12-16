import ManyakAnalytics
import ManyakTesting
import Testing

@testable import ManyakCommon
@testable import ManyakOnboarding

@MainActor
@Suite("온보딩 Store")
struct StoryOnboardingStoreTests {
    private let stories = FakePopularOriginals()
    private let chats = FakeChats()
    private let analytics = AnalyticsLog()
    private let clock = ManualClock()
    private let member = MemberFlag()

    private func makeStore() -> (StoryOnboardingStore, CollectedEffects<StoryOnboardingEffect>) {
        let store = StoryOnboardingStore(
            stories: stories,
            chats: chats,
            analytics: analytics,
            clock: clock,
            isMember: { [member] in member.isMember }
        )
        return (store, CollectedEffects(store.effects()))
    }

    private func loadedStore(_ count: Int = 3) async -> (StoryOnboardingStore, CollectedEffects<StoryOnboardingEffect>)
    {
        let (store, effects) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { stories.calls.waitingCount == 1 })
        stories.calls.resolve(.success((0..<count).map(story)))
        #expect(await waitUntil { store.state.phase == (count == 0 ? .empty : .ready) })
        return (store, effects)
    }

    @Test("처음 보이면 진입을 한 번 기록하고 첫 페이지를 읽으며 다시 보여도 다시 읽지 않는다")
    func appearsOnce() async {
        let (store, _) = await loadedStore()
        #expect(store.state.selectedStory?.story.id == "s0")
        store.send(.appeared)
        #expect(await waitUntil { !store.hasRunningTasks })
        #expect(stories.calls.callCount == 1)
        #expect(analytics.names == ["client_storyOnboarding_viewed"])
    }

    @Test("조회 실패는 실패 화면과 기록이고 다시 시도로 다시 읽는다. 빈 목록은 채팅을 시작할 수 없다")
    func failureAndEmpty() async {
        let (store, _) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { stories.calls.waitingCount == 1 })
        stories.calls.resolve(.failure(.network))
        #expect(await waitUntil { store.state.phase == .failed })
        #expect(analytics.names.last == "client_storyOnboarding_loadError_shown")

        store.send(.retry)
        #expect(await waitUntil { stories.calls.waitingCount == 1 && store.state.phase == .loading })
        stories.calls.resolve(.success([]))
        #expect(await waitUntil { store.state.phase == .empty })
        #expect(store.state.selectedStory == nil)
        store.send(.startChat)
        #expect(await waitUntil { !store.hasRunningTasks })
        #expect(chats.requests.isEmpty)
    }

    @Test("가운데에 1초 머문 카드만 노출로 세고 스토리마다 한 번이며 스쳐 간 카드는 세지 않는다")
    func dwellImpressions() async throws {
        let (store, _) = await loadedStore()
        store.send(.select(index: 0))
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        store.send(.select(index: 1))
        #expect(await waitUntil { store.state.selectedIndex == 1 && clock.pendingSleepCount == 1 })
        clock.advance(by: .seconds(1))
        #expect(await waitUntil { analytics.events.count == 2 })
        let impressed = try #require(analytics.events.last)
        #expect(impressed.name == "client_storyOnboarding_storyCard_impressed")
        #expect(impressed.properties == ["story_id": .string("s1"), "position": .int(1)])

        store.send(.select(index: 1))
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        clock.advance(by: .seconds(1))
        #expect(await waitUntil { !store.hasRunningTasks })
        #expect(analytics.events.count == 2)

        store.send(.create)
        #expect(await waitUntil { analytics.events.count == 3 })
        #expect(analytics.events.last?.properties == ["browsed_count": .int(1)])
    }

    @Test("상세는 누른 계기와 순번을 기록하고 연다")
    func openStory() async throws {
        let (store, effects) = await loadedStore()
        store.send(.openStory(index: 2, source: .button))
        #expect(await waitUntil { effects.received == [.openStory(storyId: "s2")] })
        let event = try #require(analytics.events.last)
        #expect(event.name == "client_storyOnboarding_detailButton_clicked")
        #expect(event.properties == ["story_id": .string("s2"), "position": .int(2), "source": .string("button")])
    }

    @Test("채팅 시작은 가운데 스토리로 기본값 채팅 하나를 만들고 성공하면 잠금을 풀지 않는다")
    func startChatOnce() async throws {
        let (store, effects) = await loadedStore()
        store.send(.select(index: 2))
        store.send(.startChat)
        store.send(.startChat)
        #expect(await waitUntil { chats.calls.waitingCount == 1 && store.state.isStartingChat })
        #expect(chats.requests == [FakeChats.Request(storyId: "s2", startSettingId: nil, personaId: nil)])
        let clicked = try #require(analytics.events.last)
        #expect(clicked.name == "client_storyOnboarding_chatStartButton_clicked")
        #expect(clicked.properties == ["story_id": .string("s2"), "position": .int(2), "browsed_count": .int(0)])

        chats.calls.resolve(.success("c1"))
        #expect(await waitUntil { effects.received == [.chatStarted(storyId: "s2", chatId: "c1")] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.isStartingChat)
        store.send(.startChat)
        #expect(await waitUntil { !store.hasRunningTasks || store.runningTaskCount == 1 })
        #expect(chats.calls.callCount == 1)
    }

    @Test("채팅을 만드는 동안은 상세와 직접 만들기로 가지 않는다")
    func lockedWhileStarting() async {
        let (store, effects) = await loadedStore()
        store.send(.startChat)
        store.send(.openStory(index: 0, source: .card))
        store.send(.create)
        #expect(await waitUntil { chats.calls.waitingCount == 1 && store.state.isStartingChat })
        store.send(.openStory(index: 1, source: .button))
        store.send(.create)
        // 앞 Intent가 모두 처리됐는지 뒤따른 선택이 반영되는 것으로 확인합니다.
        store.send(.select(index: 2))
        #expect(await waitUntil { store.state.selectedIndex == 2 })
        #expect(effects.received.isEmpty)
        #expect(!analytics.names.contains("client_storyOnboarding_createButton_clicked"))
        #expect(!analytics.names.contains("client_storyOnboarding_detailButton_clicked"))
    }

    @Test("상세를 열면 가운데에 머문 시간 재기를 멈춘다")
    func openStoryStopsDwell() async {
        let (store, effects) = await loadedStore()
        store.send(.select(index: 0))
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        store.send(.openStory(index: 0, source: .card))
        #expect(await waitUntil { effects.received == [.openStory(storyId: "s0")] && clock.pendingSleepCount == 0 })
        clock.advance(by: .seconds(1))
        #expect(!analytics.names.contains("client_storyOnboarding_storyCard_impressed"))
    }

    @Test("채팅 생성이 실패하면 기록하고 잠금을 풀어 다시 시작할 수 있다")
    func startChatFailure() async {
        let (store, effects) = await loadedStore()
        store.send(.startChat)
        #expect(await waitUntil { chats.calls.waitingCount == 1 })
        chats.calls.resolve(.failure(.network))
        #expect(await waitUntil { effects.received == [.chatStartFailed] && !store.state.isStartingChat })
        #expect(analytics.names.last == "client_storyOnboarding_chatStartError_shown")
        store.send(.startChat)
        #expect(await waitUntil { chats.calls.waitingCount == 1 })
    }

    @Test("완료 이벤트는 채팅이면 계기와 ID를, 직접 만들기면 동작만 싣는다")
    func completionEvents() {
        let chat = StoryOnboardingCompletion.chat(storyId: "s1", chatId: "c1", fromDetail: true).analyticsEvent
        #expect(chat.name == "client_storyOnboarding_completed")
        #expect(
            chat.properties == [
                "action": .string("chat"), "source": .string("storyDetail"), "story_id": .string("s1"),
                "chat_id": .string("c1"),
            ]
        )
        #expect(StoryOnboardingCompletion.create.analyticsEvent.properties == ["action": .string("create")])
        #expect(StoryOnboardingCompletion.browse.analyticsEvent.properties == ["action": .string("browse")])
        #expect(StoryOnboardingCompletion.login.analyticsEvent.properties == ["action": .string("login")])
    }

    @Test("게스트가 채팅을 시작하면 로그인을 요청하고, 로그인 뒤 고른 스토리로 만들며 누르기는 한 번만 센다")
    func guestStartsChatAfterLogin() async {
        member.isMember = false
        let (store, effects) = await loadedStore()
        store.send(.select(index: 1))
        store.send(.startChat)
        #expect(await waitUntil { effects.received == [.loginRequired(.startChat)] })
        #expect(chats.requests.isEmpty)
        #expect(!store.state.isStartingChat)

        member.isMember = true
        store.send(.signedIn(.startChat))
        #expect(await waitUntil { chats.calls.waitingCount == 1 && store.state.isStartingChat })
        #expect(chats.requests.map(\.storyId) == ["s1"])
        #expect(analytics.names.count(where: { $0 == "client_storyOnboarding_chatStartButton_clicked" }) == 1)

        chats.calls.resolve(.failure(.network))
        #expect(await waitUntil { effects.received.last == .chatStartFailed && !store.state.isStartingChat })
        #expect(store.state.selectedStory?.story.id == "s1")
        // 이미 회원이라 다시 누르면 로그인 없이 바로 만듭니다.
        store.send(.startChat)
        #expect(await waitUntil { chats.calls.waitingCount == 1 })
    }

    @Test("게스트의 직접 만들기와 로그인은 로그인 뒤에 이어 가고 둘러보기는 로그인 없이 홈으로 간다")
    func guestActions() async {
        member.isMember = false
        let (store, effects) = await loadedStore()
        store.send(.create)
        #expect(await waitUntil { effects.received == [.loginRequired(.create)] })
        store.send(.login)
        #expect(await waitUntil { effects.received.last == .loginRequired(.login) })
        store.send(.browse)
        #expect(await waitUntil { effects.received.last == .openHome(.browse) })

        member.isMember = true
        store.send(.signedIn(.create))
        #expect(await waitUntil { effects.received.last == .openCreate })
        store.send(.signedIn(.login))
        #expect(await waitUntil { effects.received.last == .openHome(.login) })
        #expect(analytics.names.count(where: { $0 == "client_storyOnboarding_createButton_clicked" }) == 1)
    }
}
