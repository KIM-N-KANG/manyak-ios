import Foundation
import ManyakTesting
import Testing

@testable import ManyakChat
@testable import ManyakCommon

@MainActor
@Suite("채팅방 백그라운드 전환과 복귀")
struct ChatBackgroundStoreTests {
    private let analytics = AnalyticsLog()
    private let details = FakeChatDetails()
    private let streams = FakeStreams()
    private let clock = ManualClock()

    private func opened(_ detail: ChatDetail) async -> (ChatRoomStore, CollectedEffects<ChatRoomEffect>) {
        let store = ChatRoomStore(
            chatId: "chat-1",
            details: details,
            models: FakeChatModels(),
            streams: streams,
            choices: FakeChoices(),
            preferences: FakeChatPreferences(choicesEnabled: false),
            trials: nil,
            credits: StubMemberCredit(),
            menu: ChatMenuFakes().services,
            analytics: analytics,
            clock: clock
        )
        let effects = CollectedEffects(store.effects())
        store.send(.appeared)
        _ = await waitUntil { details.calls.waitingCount == 1 }
        details.calls.resolve(.success(detail))
        _ = await waitUntil { store.state.content == .room }
        return (store, effects)
    }

    private func send(_ store: ChatRoomStore, _ text: String) async {
        if let id = store.state.composer.blocks.last?.id { store.send(.composer(.editBlock(id: id, text: text))) }
        _ = await waitUntil { store.state.composer.hasInput }
        store.send(.send)
        _ = await waitUntil { streams.calls.waitingCount == 1 }
    }

    private func pause(_ store: ChatRoomStore) async {
        store.send(.enteredBackground)
        _ = await waitUntil { store.state.generationProgress?.isPaused == true }
    }

    private var sentCount: Int {
        streams.requests.filter { if case .continue = $0 { true } else { false } }.count
    }

    @Test("받는 중 백그라운드로 가면 수신만 끊고 조각과 잠금을 두며, 복귀하면 아는 생성 ID로 곧바로 다시 받는다")
    func pausesWhileReceivingAndReconnectsOnReturn() async {
        let (store, effects) = await opened(chatDetail(turns: [turn(1)]))
        await send(store, "문을 연다")
        await streams.emit(.started(generationId: "g1"))
        await streams.emit(.token("앞"))
        #expect(await waitUntil { store.state.generation?.pieces == [.text("앞")] })
        await pause(store)
        #expect(await waitUntil { streams.calls.waitingCount == 0 })
        #expect(store.state.generation?.pieces == [.text("앞")])
        #expect(store.state.isGenerating)
        store.send(.leftBackground)
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        #expect(streams.requests.last == .reconnect(generationId: "g1"))
        #expect(clock.pendingSleepCount == 0)
        await streams.emit(.started(generationId: "g1"))
        #expect(await waitUntil { store.state.generation?.pieces == [] })
        await streams.emit(.token("앞뒤"))
        streams.calls.resolve(.success(.completed))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1), turn(2)])))
        #expect(await waitUntil { !store.state.isGenerating && store.state.detail?.turns.count == 2 })
        #expect(store.state.generationProgress == nil)
        #expect(effects.received.isEmpty)
        #expect(sentCount == 1)
    }

    @Test("생성 ID를 받기 전에 끊기고 상세에 생성이 없으면 다시 보내지 않고 실패를 알리며 입력을 되살린다")
    func pausesBeforeStartedAndSettlesThroughDetail() async {
        let (store, effects) = await opened(chatDetail(turns: [turn(1)]))
        await send(store, "문을 연다")
        await pause(store)
        #expect(await waitUntil { streams.calls.waitingCount == 0 })
        #expect(effects.received.isEmpty)
        store.send(.leftBackground)
        // 아는 생성 ID가 없으니 상세에서 진행 중 생성을 찾습니다.
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1)])))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1)])))
        #expect(await waitUntil { effects.received == [.streamFailed] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(!store.state.isGenerating)
        #expect(store.state.composer.userInput == "문을 연다")
        #expect(streams.requests.count == 1)
    }

    @Test("확인 중에 끊기면 복귀 때 다시 따라가지 않고 같은 결과로 확인해 409를 조용히 처리한다")
    func pausesWhileSettlingAndSettlesSameResult() async {
        let (store, effects) = await opened(chatDetail(turns: [turn(1)]))
        await send(store, "문을 연다")
        streams.calls.resolve(.success(.rejected(status: 409, error: .server(status: 409, code: nil, requestId: nil))))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        await pause(store)
        #expect(await waitUntil { details.calls.waitingCount == 0 })
        await store.awaitDispatchedEvents()
        #expect(store.state.generationProgress?.settling?.result == .rejected(status: 409))
        store.send(.leftBackground)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1)])))
        #expect(await waitUntil { !store.state.isGenerating })
        #expect(store.state.composer.userInput == "문을 연다")
        #expect(effects.received.isEmpty)
        #expect(streams.requests.count == 1)
    }

    @Test("복귀 중 다시 백그라운드로 가면 그 작업을 끊고 다음 복귀에 같은 값과 새 차례 예산으로 다시 시작한다")
    func pausesAgainWhileResuming() async {
        let (store, effects) = await opened(chatDetail(turns: [turn(1)]))
        await send(store, "문을 연다")
        await streams.emit(.started(generationId: "g1"))
        await pause(store)
        store.send(.leftBackground)
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        // 이번 복귀의 첫 재연결이 끊겨 1초를 기다리는 중입니다.
        streams.calls.resolve(.success(.dropped))
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        await pause(store)
        #expect(await waitUntil { clock.pendingSleepCount == 0 })
        store.send(.leftBackground)
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        // 끊긴 차례에서 새 생성 ID를 받지 못했어도 남긴 ID로 즉시 다시 붙습니다.
        #expect(clock.pendingSleepCount == 0)
        #expect(streams.requests.filter { $0 == .reconnect(generationId: "g1") }.count == 2)
        streams.calls.resolve(.success(.completed))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1), turn(2)])))
        #expect(await waitUntil { !store.state.isGenerating })
        #expect(effects.received.isEmpty)
        #expect(sentCount == 1)
    }

    @Test("보관이 끝난 생성은 재연결이 404로 열리지 못하면 다음 차례의 상세로 판정해 확정 턴을 보인다")
    func expiredGenerationSettlesThroughDetail() async {
        let (store, effects) = await opened(chatDetail(turns: [turn(1)]))
        await send(store, "문을 연다")
        await streams.emit(.started(generationId: "g1"))
        await pause(store)
        store.send(.leftBackground)
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        streams.calls.resolve(.success(.rejected(status: 404, error: .server(status: 404, code: nil, requestId: nil))))
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        clock.advance(by: .seconds(1))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1), turn(2)])))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1), turn(2)])))
        #expect(await waitUntil { !store.state.isGenerating && store.state.detail?.turns.count == 2 })
        #expect(effects.received.isEmpty)
        #expect(sentCount == 1)
    }

    @Test("백그라운드에서 진입 상세를 받아 이어받기를 시작하면 곧바로 끊고 복귀 때 다시 붙는다")
    func resumeStartedInBackgroundWaitsForReturn() async {
        let store = ChatRoomStore(
            chatId: "chat-1",
            details: details,
            models: FakeChatModels(),
            streams: streams,
            choices: FakeChoices(),
            preferences: FakeChatPreferences(choicesEnabled: false),
            trials: nil,
            credits: StubMemberCredit(),
            menu: ChatMenuFakes().services,
            analytics: analytics,
            clock: clock
        )
        store.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        store.send(.enteredBackground)
        #expect(await waitUntil { store.isInBackground })
        details.calls.resolve(.success(chatDetail(turns: [turn(1)], generating: generating("g9"))))
        #expect(await waitUntil { store.state.generationProgress?.isPaused == true })
        #expect(await waitUntil { streams.calls.waitingCount == 0 })
        store.send(.leftBackground)
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        #expect(streams.requests.last == .reconnect(generationId: "g9"))
    }

    @Test("생성이 없으면 백그라운드와 복귀에 아무것도 하지 않고 상세도 다시 읽지 않는다")
    func idleRoomIgnoresBackground() async {
        let (store, _) = await opened(chatDetail(turns: [turn(1)]))
        store.send(.enteredBackground)
        store.send(.leftBackground)
        // Intent는 차례대로 처리하므로 뒤에 보낸 입력이 반영되면 복귀 처리도 끝났습니다.
        if let id = store.state.composer.blocks.last?.id { store.send(.composer(.editBlock(id: id, text: "문"))) }
        #expect(await waitUntil { store.state.composer.hasInput })
        #expect(details.calls.callCount == 1)
        #expect(streams.requests.isEmpty)
        #expect(store.state.generationProgress == nil)
    }
}
