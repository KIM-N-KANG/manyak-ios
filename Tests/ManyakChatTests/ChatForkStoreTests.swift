import Foundation
import ManyakNetwork
import ManyakTesting
import Testing

@testable import ManyakChat
@testable import ManyakCommon

@MainActor
@Suite("채팅방 포크")
struct ChatForkStoreTests {
    private let analytics = AnalyticsLog()
    private let details = FakeChatDetails()
    private let streams = FakeStreams()
    private let menu = ChatMenuFakes()

    private func opened(
        _ detail: ChatDetail = chatDetail(turns: [turn(1), turn(2), turn(3)])
    ) async -> (ChatRoomStore, CollectedEffects<ChatRoomEffect>) {
        let store = ChatRoomStore(
            chatId: "chat-1",
            details: details,
            models: FakeChatModels(),
            streams: streams,
            choices: FakeChoices(),
            preferences: FakeChatPreferences(),
            trials: nil,
            credits: StubMemberCredit(),
            menu: menu.services,
            analytics: analytics,
            clock: ManualClock()
        )
        let effects = CollectedEffects(store.effects())
        store.send(.appeared)
        _ = await waitUntil { details.calls.waitingCount == 1 }
        details.calls.resolve(.success(detail))
        _ = await waitUntil { store.state.content == .room && !store.isRunning(ChatRoomStore.Work.models) }
        return (store, effects)
    }

    /// 버튼을 눌러 확인 창을 열고 확정해 포크 요청을 시작합니다.
    private func confirmFork(_ store: ChatRoomStore, turnId: Int64 = 2) async {
        store.send(.turn(.fork(turnId: turnId)))
        #expect(await waitUntil { store.state.pendingTurnConfirmation == .fork(turnId: turnId) })
        store.send(.turn(.confirm(.fork(turnId: turnId))))
        #expect(await waitUntil { menu.actions.forks.waitingCount == 1 && store.state.isForking })
    }

    @Test("포크 버튼은 클릭을 세고 확인 창만 열며 닫으면 요청하지 않는다")
    func askAndCancel() async {
        let (store, _) = await opened()
        store.send(.turn(.fork(turnId: 2)))
        #expect(await waitUntil { store.state.pendingTurnConfirmation == .fork(turnId: 2) })
        #expect(analytics.names.last == "client_chat_forkButton_clicked")
        #expect(analytics.events.last?.properties["turn_number"] == .int(2))
        store.send(.turn(.cancelConfirmation))
        #expect(await waitUntil { store.state.pendingTurnConfirmation == nil })
        #expect(menu.actions.forkedTurnIds.isEmpty)
    }

    @Test("확정하면 그 턴으로 포크하고 201의 새 채팅으로 이 방을 바꾸므로 잠금을 풀지 않는다")
    func success() async {
        let (store, effects) = await opened()
        let before = store.state.detail
        await confirmFork(store)
        #expect(menu.actions.forkedTurnIds == [2])
        menu.actions.forks.resolve(.success("chat-2"))
        #expect(await waitUntil { effects.received == [.openChat(chatId: "chat-2")] })
        // 작업이 끝나며 보낸 Event까지 반영된 뒤에 봐야 늦게 풀리는 잠금을 놓치지 않습니다.
        #expect(await waitUntil { !store.isRunning(ChatRoomStore.Work.fork) })
        await store.awaitDispatchedEvents()
        #expect(store.state.isForking)
        #expect(store.state.isForkLocked)
        #expect(store.state.detail == before)
        #expect(streams.requests.isEmpty)
    }

    @Test("실패하면 실패를 알리고 지금 방에 머물며 다시 포크할 수 있다")
    func failure() async {
        let (store, effects) = await opened()
        await confirmFork(store)
        menu.actions.forks.resolve(.failure(.server(status: 404, code: nil, requestId: nil)))
        #expect(await waitUntil { effects.received == [.forkFailed] && !store.state.isForking })
        #expect(store.state.content == .room)
        await confirmFork(store)
        #expect(menu.actions.forkedTurnIds == [2, 2])
    }

    @Test("포크 요청 중에는 두 번째 포크, 새 채팅과 삭제를 시작하지 않는다")
    func lockedWhileForking() async {
        let (store, effects) = await opened()
        await confirmFork(store)
        store.send(.turn(.confirm(.fork(turnId: 1))))
        store.send(.turn(.fork(turnId: 1)))
        store.send(.menu(.newChat))
        store.send(.menu(.delete))
        // Intent는 차례로 처리하므로 마지막 Intent가 반영되면 앞의 Intent도 처리를 마쳤습니다.
        store.send(.menu(.openHistory))
        #expect(await waitUntil { store.state.menu.history != nil })
        #expect(menu.actions.forks.callCount == 1)
        #expect(menu.actions.starts.callCount == 0)
        #expect(store.state.pendingTurnConfirmation == nil)
        #expect(!store.state.menu.isDeleteConfirmPresented)
        #expect(analytics.names.filter { $0 == "client_chat_forkButton_clicked" }.count == 1)
        #expect(effects.received.isEmpty)
    }

    /// 새 턴을 시작하는 조작을 모두 보냅니다. 마지막 Intent가 반영되면 앞의 Intent도 처리를 마쳤습니다.
    private func tryStartingTurns(_ store: ChatRoomStore) async {
        store.send(.composer(.editBlock(id: store.state.composer.blocks[0].id, text: "쓰던 입력")))
        store.send(.send)
        store.send(.suggestion(.send(position: 0)))
        store.send(.turn(.regenerate(turnId: 3)))
        store.send(.turn(.confirm(.regenerate(turnId: 3))))
        store.send(.turn(.edit(turnId: 1)))
        store.send(.turn(.confirm(.edit(turnId: 1, userInput: "고친 입력", laterTurnCount: 2))))
        store.send(.composer(.lockedInputTapped))
        store.send(.menu(.openHistory))
        #expect(await waitUntil { store.state.menu.history != nil })
        await store.awaitDispatchedEvents()
    }

    @Test("포크 요청 중에는 새 턴을 시작하지 않고, 실패하면 쓰던 입력을 그대로 두고 다시 보낼 수 있다")
    func turnsLockedWhileForking() async {
        let (store, effects) = await opened()
        await confirmFork(store)
        #expect(store.state.isLocked)
        await tryStartingTurns(store)
        #expect(streams.requests.isEmpty)
        #expect(!store.state.isGenerating)
        #expect(store.state.editing == nil)
        #expect(store.state.pendingTurnConfirmation == nil)
        // 잠긴 입력칸 안내는 응답을 만드는 중이라는 문구라 띄우지 않습니다.
        #expect(effects.received.isEmpty)
        menu.actions.forks.resolve(.failure(.server(status: 404, code: nil, requestId: nil)))
        #expect(await waitUntil { !store.state.isLocked })
        #expect(store.state.composer.userInput.contains("쓰던 입력"))
        store.send(.send)
        #expect(await waitUntil { store.state.isGenerating })
    }

    @Test("새 채팅을 만드는 중에는 새 턴을 시작하지 않는다")
    func turnsLockedWhileStartingNewChat() async {
        let (store, effects) = await opened()
        store.send(.menu(.newChat))
        #expect(await waitUntil { store.state.menu.isStartingNewChat })
        #expect(store.state.isLocked)
        await tryStartingTurns(store)
        #expect(streams.requests.isEmpty)
        #expect(!store.state.isGenerating)
        #expect(store.state.editing == nil)
        #expect(effects.received.isEmpty)
    }

    @Test("생성 중에는 포크 확인 창을 열지 않고 확정도 요청하지 않는다")
    func lockedWhileGenerating() async {
        let (store, effects) = await opened()
        store.send(.turn(.regenerate(turnId: 3)))
        store.send(.turn(.confirm(.regenerate(turnId: 3))))
        #expect(await waitUntil { streams.calls.waitingCount == 1 && store.state.isGenerating })
        store.send(.turn(.fork(turnId: 1)))
        store.send(.turn(.confirm(.fork(turnId: 1))))
        store.send(.composer(.lockedInputTapped))
        #expect(await waitUntil { effects.received == [.inputLocked] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.pendingTurnConfirmation == nil)
        #expect(!store.state.isForking)
        #expect(menu.actions.forks.callCount == 0)
        #expect(!analytics.names.contains("client_chat_forkButton_clicked"))
    }

    @Test("엔딩에 닿은 턴도 포크하고 응답이 없는 턴은 포크하지 않는다")
    func forkableTurns() async {
        let blank = ChatTurn(id: 9, userInput: "입력 9", aiOutput: " ", choices: [], reachedEnding: nil)
        let (store, _) = await opened(chatDetail(turns: [turn(1, ending: "엔딩"), blank]))
        store.send(.turn(.fork(turnId: 9)))
        store.send(.turn(.fork(turnId: 1)))
        #expect(await waitUntil { store.state.pendingTurnConfirmation == .fork(turnId: 1) })
        #expect(analytics.names.filter { $0 == "client_chat_forkButton_clicked" }.count == 1)
    }

    @Test("포크 확인 알림창은 시작하기가 기본 역할인 확정이다")
    func confirmationAlertCopy() {
        let copy = ChatTurnConfirmationCopy(.fork(turnId: 1))
        #expect(copy.title == ChatText.forkConfirmTitle)
        #expect(copy.message == ChatText.forkConfirmDescription)
        #expect(copy.confirm == "시작하기")
        #expect(!copy.isDestructive)
    }

    @Test("새 채팅이 방을 바꾸는 중에는 포크 버튼을 잠그고 포크하지 않는다")
    func lockedWhileStartingNewChat() async {
        let (store, _) = await opened()
        store.send(.menu(.newChat))
        #expect(await waitUntil { store.state.menu.isStartingNewChat })
        #expect(store.state.isForkLocked)
        store.send(.turn(.fork(turnId: 1)))
        store.send(.menu(.openHistory))
        #expect(await waitUntil { store.state.menu.history != nil })
        #expect(store.state.pendingTurnConfirmation == nil)
        #expect(!analytics.names.contains("client_chat_forkButton_clicked"))
    }

    @Test("포크 요청 본문은 복사할 마지막 턴 ID 하나다")
    func requestBody() throws {
        let body = try JSONSerialization.jsonObject(
            with: ServerJSON.makeEncoder().encode(ChatForkRequestDTO(turnId: 3))
        )
        #expect(body as? NSDictionary == ["turnId": 3])
    }
}
