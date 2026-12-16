import Foundation
import ManyakAnalytics
import ManyakTesting
import Testing

@testable import ManyakChat
@testable import ManyakCommon

@MainActor
@Suite("첫 채팅 투어와 추천 안내")
struct ChatTourStoreTests {
    private let analytics = AnalyticsLog()
    private let details = FakeChatDetails()
    private let streams = FakeStreams()
    private let clock = ManualClock()

    private func opened(
        _ detail: ChatDetail = chatDetail(),
        preferences: FakeChatPreferences = FakeChatPreferences(tourSeen: false)
    ) async -> ChatRoomStore {
        let store = ChatRoomStore(
            chatId: "chat-1",
            details: details,
            models: FakeChatModels(),
            streams: streams,
            choices: FakeChoices(),
            preferences: preferences,
            trials: nil,
            credits: StubMemberCredit(),
            menu: ChatMenuFakes().services,
            analytics: analytics,
            clock: clock
        )
        store.send(.appeared)
        _ = await waitUntil { details.calls.waitingCount == 1 }
        details.calls.resolve(.success(detail))
        _ = await waitUntil { store.state.content == .room }
        return store
    }

    /// 판정 대기를 지나 투어가 열린 방입니다.
    private func touring(
        preferences: FakeChatPreferences = FakeChatPreferences(tourSeen: false)
    ) async -> ChatRoomStore {
        let store = await opened(preferences: preferences)
        _ = await waitUntil { clock.pendingSleepCount == 1 }
        clock.advance(by: ChatRoomStore.tourOpenDelay)
        _ = await waitUntil { store.state.tour != nil }
        return store
    }

    private var tourEvents: [AnalyticsEvent] {
        analytics.events.filter { $0.name.contains("tour") }
    }

    // MARK: 노출 판정

    @Test("본 적 없는 기기의 턴 없는 방은 200ms 뒤 블럭 입력 스텝으로 열고 그 순간 기록과 노출을 남긴다")
    func opensAfterDelay() async {
        let preferences = FakeChatPreferences(tourSeen: false)
        let store = await opened(preferences: preferences)
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        #expect(store.state.tour == nil)
        #expect(store.state.isTourUndecided)
        clock.advance(by: .milliseconds(199))
        await store.awaitDispatchedEvents()
        #expect(store.state.tour == nil)
        clock.advance(by: .milliseconds(1))
        #expect(await waitUntil { store.state.tour != nil })
        #expect(!store.state.isTourUndecided)
        #expect(store.state.tour == ChatTourState(steps: [.addBlocks, .settings, .randomSend], current: nil))
        #expect(preferences.tourMarks == 1)
        #expect(tourEvents == [.chatTourShown(chatId: "chat-1")])
    }

    @Test("일반 입력의 첫 스텝은 상황 추가 하나다")
    func plainInputFirstStep() async {
        let store = await touring(preferences: FakeChatPreferences(inputMode: .plain, tourSeen: false))
        #expect(store.state.tour?.steps == [.addEmphasis, .settings, .randomSend])
    }

    @Test("본 기기나 턴이 있는 방은 판정을 기다리지 않고 기록하지 않는다")
    func skipsSeenDeviceOrTurns() async {
        let seen = FakeChatPreferences()
        let seenStore = await opened(preferences: seen)
        await seenStore.awaitDispatchedEvents()
        #expect(clock.pendingSleepCount == 0)
        let fresh = FakeChatPreferences(tourSeen: false)
        let withTurns = await opened(chatDetail(turns: [turn(1)]), preferences: fresh)
        await withTurns.awaitDispatchedEvents()
        #expect(clock.pendingSleepCount == 0)
        #expect(seenStore.state.tour == nil && withTurns.state.tour == nil)
        #expect(!seenStore.state.isTourUndecided)
        #expect(await waitUntil { !withTurns.state.isTourUndecided })
        #expect(fresh.tourMarks == 0)
        #expect(tourEvents.isEmpty)
    }

    @Test("기다리는 사이 보내 생성이 시작되면 이번 방에서는 열지 않고 기록하지 않는다")
    func sendDuringWaitSkips() async {
        let preferences = FakeChatPreferences(tourSeen: false)
        let store = await opened(preferences: preferences)
        _ = await waitUntil { clock.pendingSleepCount == 1 }
        if let id = store.state.composer.blocks.last?.id {
            store.send(.composer(.editBlock(id: id, text: "문을 연다")))
        }
        store.send(.send)
        #expect(await waitUntil { streams.calls.waitingCount == 1 && store.state.isGenerating })
        clock.advance(by: ChatRoomStore.tourOpenDelay)
        _ = await waitUntil { clock.pendingSleepCount == 0 }
        #expect(await waitUntil { !store.state.isTourUndecided })
        #expect(store.state.tour == nil)
        #expect(preferences.tourMarks == 0)
        #expect(!preferences.tourSeen)
        #expect(tourEvents.isEmpty)
    }

    @Test("서버가 응답을 만들고 있는 방은 이어받는 동안 투어를 열지 않고 보이지 않은 추천 안내를 기록하지 않는다")
    func generatingRoomSkips() async {
        let preferences = FakeChatPreferences(tourSeen: false, choicesHintSeen: false)
        let generating = GeneratingTurn(kind: .continue, userInput: "입력", targetTurnId: nil, generationId: "g")
        let store = await opened(chatDetail(generating: generating), preferences: preferences)
        #expect(await waitUntil { store.state.isGenerating })
        if clock.pendingSleepCount > 0 { clock.advance(by: ChatRoomStore.tourOpenDelay) }
        await store.awaitDispatchedEvents()
        #expect(store.state.tour == nil)
        #expect(preferences.tourMarks == 0)
        #expect(preferences.hintMarks == 0)
    }

    // MARK: 스텝과 종료

    @Test("스텝 도달은 앞으로만 나아가 같은 스텝을 두 번 보내지 않고 완료는 완주로 닫는다")
    func stepsAndComplete() async {
        let store = await touring()
        store.send(.tour(.show(step: 0)))
        store.send(.tour(.show(step: 0)))
        store.send(.tour(.show(step: 2)))
        store.send(.tour(.show(step: 1)))
        #expect(await waitUntil { store.state.tour?.current == 2 })
        store.send(.tour(.complete))
        #expect(await waitUntil { store.state.tour == nil })
        // 닫힌 뒤 늦게 온 조작은 버립니다.
        store.send(.tour(.skip))
        store.send(.tour(.show(step: 1)))
        await store.awaitDispatchedEvents()
        #expect(store.state.tour == nil)
        #expect(
            tourEvents == [
                .chatTourShown(chatId: "chat-1"),
                .chatTourStepViewed(chatId: "chat-1", stepNumber: 0, stepId: "add-blocks"),
                .chatTourStepViewed(chatId: "chat-1", stepNumber: 2, stepId: "random-send"),
                .chatTourCompleted(chatId: "chat-1"),
            ]
        )
    }

    @Test("건너뛰기는 보던 스텝 번호로, 스텝을 고르기 전이면 0으로 보내고 닫는다")
    func skip() async {
        let store = await touring()
        store.send(.tour(.show(step: 1)))
        store.send(.tour(.skip))
        #expect(await waitUntil { store.state.tour == nil })
        #expect(tourEvents.last == .chatTourSkipButtonClicked(chatId: "chat-1", stepNumber: 1))
        #expect(tourEvents.contains(.chatTourStepViewed(chatId: "chat-1", stepNumber: 1, stepId: "settings")))

        let early = await touring()
        early.send(.tour(.skip))
        #expect(await waitUntil { early.state.tour == nil })
        #expect(tourEvents.last == .chatTourSkipButtonClicked(chatId: "chat-1", stepNumber: 0))
    }

    @Test("외부 진입은 열린 투어를 분석 없이 닫고 기다리던 판정을 취소한다")
    func externalEntry() async {
        let store = await touring()
        store.send(.dismissForExternalEntry)
        #expect(await waitUntil { store.state.tour == nil })
        #expect(tourEvents == [.chatTourShown(chatId: "chat-1")])

        let preferences = FakeChatPreferences(tourSeen: false)
        let waiting = await opened(preferences: preferences)
        _ = await waitUntil { clock.pendingSleepCount == 1 }
        waiting.send(.dismissForExternalEntry)
        #expect(await waitUntil { clock.pendingSleepCount == 0 && !waiting.state.isTourUndecided })
        #expect(waiting.state.tour == nil)
        #expect(preferences.tourMarks == 0)
    }

    // MARK: 추천 안내

    @Test("본 적 없는 기기의 턴 없는 방은 처음 추천 위에 안내를 두고 보인 순간 기록하며 이 방에서는 유지한다")
    func choicesHint() async {
        let preferences = FakeChatPreferences(choicesHintSeen: false)
        let store = await opened(preferences: preferences)
        #expect(await waitUntil { preferences.hintMarks == 1 })
        #expect(store.state.suggestions.showsHint)
        #expect(store.state.transcript.last == .suggestions(store.state.suggestions, progress: nil))
        #expect(preferences.choicesHintSeen)
        #expect(store.state.suggestions.showsHint)
    }

    @Test("본 기기와 턴이 있는 방에는 안내를 두지 않고 턴이 있는 방은 기록하지 않는다")
    func choicesHintHidden() async {
        let seen = await opened(preferences: FakeChatPreferences())
        #expect(!seen.state.suggestions.showsHint)
        let fresh = FakeChatPreferences(choicesHintSeen: false)
        let withTurns = await opened(chatDetail(turns: [turn(1)]), preferences: fresh)
        await withTurns.awaitDispatchedEvents()
        #expect(!withTurns.state.suggestions.showsHint)
        #expect(fresh.hintMarks == 0)
    }
}
