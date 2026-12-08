import ManyakTesting
import Testing

@testable import ManyakChat

@MainActor
@Suite("맨 위에 붙일 진행 항목")
struct ChatAnchorItemTests {
    private func state(turns: [ChatTurn], generation: ChatGenerationView?) -> ChatRoomState {
        var state = ChatRoomState()
        state.detail = chatDetail(turns: turns)
        state.generation = generation
        return state
    }

    @Test("생성이 없으면 붙일 항목이 없다")
    func noneWithoutGeneration() {
        #expect(state(turns: [turn(1)], generation: nil).anchorItemId == nil)
    }

    @Test("이어쓰기와 입력 수정은 진행 블록, 재생성은 사용자 입력을 둔 그 턴을 붙인다")
    func anchorsInProgressItem() {
        let next = ChatGenerationView(kind: .continue, userInput: "문을 연다", realtimeImage: false)
        #expect(state(turns: [turn(1), turn(2)], generation: next).anchorItemId == "generation")
        let edit = ChatGenerationView(kind: .edit(turnId: 1), userInput: "고친 입력", realtimeImage: false)
        #expect(state(turns: [turn(1), turn(2)], generation: edit).anchorItemId == "generation")
        let regenerate = ChatGenerationView(kind: .regenerate(turnId: 2), userInput: nil, realtimeImage: false)
        #expect(state(turns: [turn(1), turn(2)], generation: regenerate).anchorItemId == "turn-2")
    }

    @Test("대상 턴을 찾지 못한 재생성은 끝에 둔 진행 블록을 붙인다")
    func missingTargetAnchorsTrailingBlock() {
        let regenerate = ChatGenerationView(kind: .regenerate(turnId: 9), userInput: nil, realtimeImage: false)
        #expect(state(turns: [turn(1)], generation: regenerate).anchorItemId == "generation")
    }

    @Test("같은 진행 블록이라도 새로 시작한 생성은 다른 앵커다")
    func anchorChangesPerGeneration() {
        var state = state(
            turns: [turn(1)],
            generation: ChatGenerationView(kind: .continue, userInput: "문을 연다", realtimeImage: false)
        )
        state.generationSerial = 1
        let first = state.transcriptAnchor
        state.generationSerial = 2
        #expect(first?.item == state.transcriptAnchor?.item)
        #expect(first != state.transcriptAnchor)
    }

    @Test("거절로 끝나면 응답을 확정하지 않은 생성으로 남긴다")
    func rejectedGenerationIsNotConfirmed() async {
        let details = FakeChatDetails()
        let streams = FakeStreams()
        let store = await sentStore(details: details, streams: streams)
        #expect(store.state.transcriptAnchor == ChatTranscriptAnchor(item: "generation", serial: 1))

        streams.calls.resolve(.success(.rejected(status: 409, error: .server(status: 409, code: nil, requestId: nil))))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1)])))
        #expect(await waitUntil { store.state.transcriptAnchor == nil })
        #expect(!store.state.lastGenerationConfirmed)
    }

    @Test("보내면 진행 블록을 붙이고 확정되면 붙일 항목이 사라진다")
    func sendAnchorsUntilConfirmed() async {
        let details = FakeChatDetails()
        let streams = FakeStreams()
        let store = await sentStore(details: details, streams: streams)
        #expect(store.state.anchorItemId == "generation")
        #expect(store.state.transcript.last?.id == "generation")

        streams.calls.resolve(.success(.completed))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1), turn(2)])))
        #expect(await waitUntil { store.state.anchorItemId == nil })
        #expect(store.state.transcript.last?.id == "turn-2")
        #expect(store.state.lastGenerationConfirmed)
    }

    /// 턴이 하나인 방을 열고 입력을 보내 생성 요청이 나간 Store입니다.
    private func sentStore(details: FakeChatDetails, streams: FakeStreams) async -> ChatRoomStore {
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
            analytics: AnalyticsLog(),
            clock: ManualClock()
        )
        store.send(.appeared)
        _ = await waitUntil { details.calls.waitingCount == 1 }
        details.calls.resolve(.success(chatDetail(turns: [turn(1)])))
        _ = await waitUntil { store.state.content == .room }
        #expect(store.state.anchorItemId == nil)

        if let id = store.state.composer.blocks.last?.id {
            store.send(.composer(.editBlock(id: id, text: "문을 연다")))
        } else {
            Issue.record("입력 칸이 없습니다")
        }
        _ = await waitUntil { store.state.composer.hasInput }
        store.send(.send)
        _ = await waitUntil { streams.calls.waitingCount == 1 }
        // 진행 블록을 여는 Event는 요청이 나간 뒤에 반영될 수 있습니다.
        await store.awaitDispatchedEvents()
        return store
    }
}
