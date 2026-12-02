import ManyakTesting
import Testing

@testable import ManyakChat
@testable import ManyakCommon

@MainActor
@Suite("채팅방 입력 영역")
struct ChatComposerStoreTests {
    private let analytics = AnalyticsLog()

    private func makeStore(mode: ChatInputMode = .block) -> ChatRoomStore {
        ChatRoomStore(
            chatId: "chat-1",
            details: FakeChatDetails(),
            models: FakeChatModels(),
            streams: FakeStreams(),
            choices: FakeChoices(),
            preferences: FakeChatPreferences(inputMode: mode),
            trials: nil,
            credits: StubMemberCredit(),
            menu: ChatMenuFakes().services,
            analytics: analytics,
            clock: ManualClock()
        )
    }

    @Test("저장한 입력 방식으로 시작하고 입력은 바로 반영한다")
    func startsWithSavedMode() async {
        let plain = makeStore(mode: .plain)
        #expect(plain.state.composer.mode == .plain)
        plain.send(.composer(.editPlain("문을 연다")))
        #expect(await waitUntil { plain.state.composer.plainText == "문을 연다" })
        let block = makeStore()
        block.send(.composer(.editBlock(id: 2, text: "안녕")))
        #expect(await waitUntil { block.state.composer.blocks.last?.text == "안녕" })
    }

    @Test("칸 추가는 이벤트를 보내고 상한에서는 추가하지 않는다")
    func addsBlocks() async {
        let store = makeStore()
        for _ in 0..<50 { store.send(.composer(.addBlock(.situation))) }
        #expect(await waitUntil { store.state.composer.blocks.count == ChatComposerDraft.maxBlocks })
        store.send(.composer(.addBlock(.dialogue)))
        store.send(.composer(.cancelBlockRemoval))
        #expect(await waitUntil { !store.hasRunningTasks })
        #expect(store.state.composer.blocks.count == ChatComposerDraft.maxBlocks)
        #expect(analytics.names.filter { $0 == "client_chat_addBlockButton_clicked" }.count == 48)
    }

    @Test("빈 칸은 바로 지우고 쓴 칸은 확인한 뒤에만 지우며 지울 때 이벤트를 보낸다")
    func removesBlocks() async {
        let store = makeStore()
        store.send(.composer(.removeBlock(id: 1)))
        #expect(await waitUntil { store.state.composer.blocks.map(\.id) == [2] })
        store.send(.composer(.editBlock(id: 2, text: "대사")))
        store.send(.composer(.removeBlock(id: 2)))
        #expect(await waitUntil { store.state.pendingBlockRemoval == 2 })
        store.send(.composer(.cancelBlockRemoval))
        #expect(await waitUntil { store.state.pendingBlockRemoval == nil })
        #expect(store.state.composer.blocks.map(\.id) == [2])
        store.send(.composer(.removeBlock(id: 2)))
        #expect(await waitUntil { store.state.pendingBlockRemoval == 2 })
        // 확인창이 닫히며 보내는 취소가 확인보다 먼저 와도 지웁니다.
        store.send(.composer(.cancelBlockRemoval))
        store.send(.composer(.confirmBlockRemoval(id: 2)))
        #expect(await waitUntil { store.state.composer.blocks.isEmpty && store.state.pendingBlockRemoval == nil })
        #expect(analytics.names == ["client_chat_removeBlockButton_clicked", "client_chat_removeBlockButton_clicked"])
    }

    @Test("잠긴 입력을 누르면 안내를 내고 상황 추가는 이벤트를 보낸다")
    func lockedAndSituation() async {
        let store = makeStore(mode: .plain)
        let effects = CollectedEffects(store.effects())
        store.send(.composer(.lockedInputTapped))
        store.send(.composer(.situationInserted))
        #expect(await waitUntil { effects.received == [.inputLocked] })
        #expect(await waitUntil { analytics.names == ["client_chat_situationInsertButton_clicked"] })
    }

    @Test("생성 중에는 입력과 칸 변경을 반영하지 않는다")
    func ignoresEditsWhileGenerating() {
        var state = ChatRoomState(inputMode: .block)
        state.generation = ChatGenerationView(kind: .continue, userInput: "보낸 입력", realtimeImage: false)
        let edited = ChatRoomStore.reduce(state, .composer(.blockEdited(id: 1, text: "늦은 입력")))
        let added = ChatRoomStore.reduce(edited, .composer(.blockAdded(.dialogue)))
        #expect(added.composer == state.composer)
    }
}
