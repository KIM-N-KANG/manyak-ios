import Foundation
import ManyakTesting
import Testing

@testable import ManyakChat
@testable import ManyakCommon

@MainActor
@Suite("채팅방 재연결과 이어받기")
struct ChatReconnectStoreTests {
    private let analytics = AnalyticsLog()
    private let details = FakeChatDetails()
    private let streams = FakeStreams()
    private let clock = ManualClock()

    private func makeStore() -> ChatRoomStore {
        ChatRoomStore(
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
    }

    private func opened(_ detail: ChatDetail) async -> (ChatRoomStore, CollectedEffects<ChatRoomEffect>) {
        let store = makeStore()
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

    @Test("받은 뒤 끊기면 아는 생성 ID로 곧바로 다시 붙어 처음부터 다시 받고 완료한다")
    func reconnectsImmediatelyWithKnownId() async {
        let (store, effects) = await opened(chatDetail(turns: [turn(1)]))
        await send(store, "문을 연다")
        await streams.emit(.started(generationId: "g1"))
        await streams.emit(.token("앞"))
        #expect(await waitUntil { store.state.generation?.pieces == [.text("앞")] })
        streams.calls.resolve(.success(.dropped))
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
        #expect(effects.received.isEmpty)
    }

    @Test("재연결은 즉시와 1, 2, 4초 뒤 최대 4회이고 다 써도 서버가 같은 생성을 만들고 있으면 입력을 되살리지 않는다")
    func reconnectBudget() async {
        let (store, effects) = await opened(chatDetail(turns: [turn(1)]))
        await send(store, "문을 연다")
        await streams.emit(.started(generationId: "g1"))
        streams.calls.resolve(.success(.dropped))
        // 첫 재연결은 아는 ID로 즉시 보내고 404로 열리지 못합니다.
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        streams.calls.resolve(.success(.rejected(status: 404, error: .server(status: 404, code: nil, requestId: nil))))
        for seconds in [1, 2, 4] {
            #expect(await waitUntil { clock.pendingSleepCount == 1 })
            clock.advance(by: .seconds(seconds))
            // 직전 차례에서 생성 ID를 받지 못했으니 상세로 찾습니다.
            #expect(await waitUntil { details.calls.waitingCount == 1 })
            details.calls.resolve(.success(chatDetail(turns: [turn(1)], generating: generating("g1"))))
            #expect(await waitUntil { streams.calls.waitingCount == 1 })
            streams.calls.resolve(
                .success(.rejected(status: 503, error: .server(status: 503, code: nil, requestId: nil)))
            )
        }
        // 차례를 다 쓴 생성이 상세에 그대로 진행 중이면 다시 따라가지 않고 실패로 끝냅니다.
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1)], generating: generating("g1", input: "문을 연다"))))
        #expect(await waitUntil { effects.received == [.streamFailed] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(streams.requests.filter { $0 == .reconnect(generationId: "g1") }.count == 4)
        #expect(!store.state.isGenerating)
        // 서버가 이미 받아 과금한 입력이라 되살리면 같은 입력을 두 번 보내게 됩니다.
        #expect(!store.state.composer.hasInput)
    }

    @Test("생성 ID를 모르면 상세로 찾고, 상세를 못 읽은 차례는 넘기며, 상세에 생성이 없으면 결과를 상세로 판정한다")
    func reconnectFindsGenerationThroughDetail() async {
        let (store, effects) = await opened(chatDetail(turns: [turn(1)]))
        await send(store, "문을 연다")
        // started 없이 끊겨 생성 ID를 모릅니다.
        streams.calls.resolve(.success(.dropped))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.failure(.network))
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        #expect(streams.calls.waitingCount == 0)
        clock.advance(by: .seconds(1))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1)], generating: generating("g1"))))
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        #expect(streams.requests.last == .reconnect(generationId: "g1"))
        streams.calls.resolve(.success(.dropped))
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        clock.advance(by: .seconds(2))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1)])))
        // 확인 단계의 상세에 새 확정 턴이 있으면 완료입니다.
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1), turn(2)])))
        #expect(await waitUntil { !store.state.isGenerating && store.state.detail?.turns.count == 2 })
        #expect(effects.received.isEmpty)
        #expect(streams.requests.filter { $0 == .reconnect(generationId: "g1") }.count == 1)
    }

    @Test("409 거절 뒤 상세에 다른 생성이 진행 중이면 입력을 되살리고 그 생성을 이어받는다")
    func conflictResumesOtherGeneration() async {
        let (store, effects) = await opened(chatDetail(turns: [turn(1)]))
        await send(store, "문을 연다")
        streams.calls.resolve(.success(.rejected(status: 409, error: .server(status: 409, code: nil, requestId: nil))))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(
            .success(chatDetail(turns: [turn(1)], generating: generating("other", input: "다른 기기 입력")))
        )
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        #expect(streams.requests.last == .reconnect(generationId: "other"))
        // 이어받기 요청이 나간 뒤에 진행 블록 반영이 도착할 수 있습니다.
        #expect(await waitUntil { store.state.generation?.userInput == "다른 기기 입력" })
        #expect(store.state.composer.userInput == "문을 연다")
        streams.calls.resolve(.success(.completed))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1), turn(2)])))
        #expect(await waitUntil { !store.state.isGenerating && store.state.detail?.turns.count == 2 })
        #expect(effects.received.isEmpty)
        // 받는 동안 잠겼던 입력은 되살린 그대로입니다.
        #expect(store.state.composer.userInput == "문을 연다")
    }

    @Test("409 거절 뒤 상세에 같은 입력의 생성이 진행 중이면 입력을 되살리지 않고 이어받으며, 그 생성이 실패하면 되살린다")
    func conflictResumesSameInputGeneration() async {
        let (store, effects) = await opened(chatDetail(turns: [turn(1)]))
        await send(store, "문을 연다")
        streams.calls.resolve(.success(.rejected(status: 409, error: .server(status: 409, code: nil, requestId: nil))))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1)], generating: generating("g1", input: "문을 연다"))))
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        #expect(streams.requests.last == .reconnect(generationId: "g1"))
        #expect(await waitUntil { store.state.generation?.userInput == "문을 연다" })
        #expect(!store.state.composer.hasInput)
        streams.calls.resolve(.success(.failed))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1)])))
        #expect(await waitUntil { effects.received == [.streamFailed] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.composer.userInput == "문을 연다")
    }

    @Test("명시적 실패 직후 상세에 실패한 그 생성이 아직 진행 중으로 보여도 입력을 되살린다")
    func failedGenerationStillListedRestores() async {
        let (store, effects) = await opened(chatDetail(turns: [turn(1)]))
        await send(store, "문을 연다")
        await streams.emit(.started(generationId: "g1"))
        streams.calls.resolve(.success(.failed))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        // 서버는 error를 보낸 뒤 환불하고 나서 생성 잠금을 풀어 상세에 잠시 남을 수 있습니다.
        details.calls.resolve(.success(chatDetail(turns: [turn(1)], generating: generating("g1", input: "문을 연다"))))
        #expect(await waitUntil { effects.received == [.streamFailed] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(!store.state.isGenerating)
        #expect(store.state.composer.userInput == "문을 연다")
    }

    @Test("결과를 모른 채 확정용 상세를 끝내 못 읽으면 입력을 되살리고 실패를 알린다")
    func unknownWithoutDetailRestores() async {
        let (store, effects) = await opened(chatDetail(turns: [turn(1)]))
        await send(store, "문을 연다")
        streams.calls.resolve(.success(.unreachable))
        for seconds in [0, 1, 2, 4] {
            if seconds > 0 {
                #expect(await waitUntil { clock.pendingSleepCount == 1 })
                clock.advance(by: .seconds(seconds))
            }
            #expect(await waitUntil { details.calls.waitingCount == 1 })
            details.calls.resolve(.failure(.network))
        }
        #expect(await waitUntil { effects.received == [.streamFailed] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        // 다시 보내면 낡은 lastTurnId가 실려 서버가 받은 요청이면 과금 없이 409로 거절됩니다.
        #expect(store.state.composer.userInput == "문을 연다")
    }

    @Test("409 거절 뒤 보낸 뒤 저장된 턴에 같은 입력이 있으면 입력을 되살리지 않고 그 턴을 보인다")
    func conflictAfterSavedSameInput() async {
        let (store, effects) = await opened(chatDetail(turns: [turn(1)]))
        await send(store, "입력 2")
        streams.calls.resolve(.success(.rejected(status: 409, error: .server(status: 409, code: nil, requestId: nil))))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1), turn(2)])))
        #expect(await waitUntil { !store.state.isGenerating && store.state.detail?.turns.count == 2 })
        #expect(await waitUntil { !store.isRunning(ChatRoomStore.Work.generation) })
        #expect(!store.state.composer.hasInput)
        #expect(effects.received.isEmpty)
    }

    @Test("응답 전 네트워크 실패 뒤 상세에 보낸 입력의 생성이 진행 중이면 이어받고, 그 생성이 실패하면 입력을 되살린다")
    func unreachableResumesSentGeneration() async {
        let (store, effects) = await opened(chatDetail(turns: [turn(1)]))
        await send(store, "문을 연다")
        streams.calls.resolve(.success(.unreachable))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1)], generating: generating("g1", input: "문을 연다"))))
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        #expect(streams.requests.last == .reconnect(generationId: "g1"))
        // 서버가 받았을 수 있는 요청이라 이어받는 동안에는 입력을 되살리지 않습니다.
        #expect(!store.state.composer.hasInput)
        streams.calls.resolve(.success(.failed))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1)])))
        #expect(await waitUntil { effects.received == [.streamFailed] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.composer.userInput == "문을 연다")
    }

    @Test("명시적 실패 뒤 상세에 다른 생성이 진행 중이면 입력을 되살리고 실패를 알린 뒤 그 생성을 이어받는다")
    func failedThenResumesOtherGeneration() async {
        let (store, effects) = await opened(chatDetail(turns: [turn(1)]))
        await send(store, "문을 연다")
        await streams.emit(.started(generationId: "g1"))
        streams.calls.resolve(.success(.failed))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1)], generating: generating("other"))))
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        // 스트림 호출은 확인 단계가 앞서 보낸 Event가 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(streams.requests.last == .reconnect(generationId: "other"))
        #expect(store.state.composer.userInput == "문을 연다")
        #expect(store.state.isGenerating)
        #expect(await waitUntil { effects.received == [.streamFailed] })
    }

    @Test("재연결을 기다리는 동안 방을 떠나면 더 붙지 않고 실패를 알리거나 기록하지 않는다")
    func leavingDuringReconnectWait() async {
        var store: ChatRoomStore? = makeStore()
        store?.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1)])))
        #expect(await waitUntil { store?.state.content == .room })
        if let id = store?.state.composer.blocks.last?.id { store?.send(.composer(.editBlock(id: id, text: "문"))) }
        #expect(await waitUntil { store?.state.composer.hasInput == true })
        store?.send(.send)
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        await streams.emit(.started(generationId: "g1"))
        streams.calls.resolve(.success(.dropped))
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        streams.calls.resolve(.success(.dropped))
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        store = nil
        #expect(await waitUntil { clock.pendingSleepCount == 0 })
        clock.advance(by: .seconds(8))
        #expect(streams.requests.count == 2)
        #expect(details.calls.waitingCount == 0)
        #expect(!analytics.names.contains("client_chat_streamError_shown"))
    }

    @Test("진입한 방에 생성 중인 턴이 있으면 보내지 않고 그 생성에 곧바로 붙는다")
    func resumesOnEntry() async {
        let store = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1)], generating: generating("g9", input: "보낸 입력"))))
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        #expect(streams.requests == [.reconnect(generationId: "g9")])
        await store.awaitDispatchedEvents()
        #expect(store.state.isGenerating)
        #expect(store.state.transcript.map(\.id).suffix(2) == ["turn-1", "generation"])
    }

    @Test("입력 수정 중인 방에 들어오면 고친 턴 자리에 진행 블록을 두고 뒤 턴을 숨긴다")
    func editResumeHidesLaterTurns() async {
        let store = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        let edit = GeneratingTurn(kind: .edit, userInput: "고친 입력", targetTurnId: 2, generationId: "g")
        details.calls.resolve(.success(chatDetail(turns: [turn(1), turn(2), turn(3)], generating: edit)))
        #expect(await waitUntil { store.state.isGenerating })
        #expect(store.state.transcript.map(\.id) == ["notice", "prologue", "turn-1", "generation"])
        let regenerate = ChatGenerationView(kind: .regenerate(turnId: 3), userInput: nil, realtimeImage: false)
        var state = store.state
        state.generation = regenerate
        #expect(state.transcript.map(\.id).suffix(3) == ["turn-1", "turn-2", "turn-3"])
        // 대상 턴을 목록에서 찾지 못해도 진행 블록은 끝에 보입니다.
        state.generation = ChatGenerationView(kind: .regenerate(turnId: 99), userInput: nil, realtimeImage: false)
        #expect(state.transcript.map(\.id).suffix(2) == ["turn-3", "generation"])
    }
}

func generating(_ id: String, input: String = "입력") -> GeneratingTurn {
    GeneratingTurn(kind: .continue, userInput: input, targetTurnId: nil, generationId: id)
}
