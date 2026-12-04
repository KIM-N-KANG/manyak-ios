import Foundation
import ManyakTesting
import Testing

@testable import ManyakChat
@testable import ManyakCommon

@MainActor
@Suite("채팅방 입력 수정")
struct ChatEditStoreTests {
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
            preferences: FakeChatPreferences(),
            trials: nil,
            credits: StubMemberCredit(),
            menu: ChatMenuFakes().services,
            analytics: analytics,
            clock: clock
        )
    }

    private static let threeTurns = chatDetail(turns: [turn(1), turn(2), turn(3)])

    private func opened(
        _ detail: ChatDetail = threeTurns
    ) async -> (ChatRoomStore, CollectedEffects<ChatRoomEffect>) {
        let store = makeStore()
        let effects = CollectedEffects(store.effects())
        store.send(.appeared)
        _ = await waitUntil { details.calls.waitingCount == 1 }
        details.calls.resolve(.success(detail))
        _ = await waitUntil { store.state.content == .room && !store.isRunning(ChatRoomStore.Work.models) }
        return (store, effects)
    }

    /// 편집기를 열고 고친 입력을 보내 확인 창까지 엽니다.
    private func submit(_ store: ChatRoomStore, turnId: Int64 = 1, draft: String = "  고친 입력 ") async {
        store.send(.turn(.edit(turnId: turnId)))
        store.send(.turn(.editDraft(turnId: turnId, text: draft)))
        store.send(.turn(.submitEdit))
        #expect(await waitUntil { store.state.pendingTurnConfirmation != nil })
    }

    /// 확인 창을 확정해 수정 요청을 시작합니다.
    private func confirmEdit(_ store: ChatRoomStore, turnId: Int64 = 1, laterTurnCount: Int = 2) async {
        await submit(store, turnId: turnId)
        store.send(.turn(.confirm(.edit(turnId: turnId, userInput: "고친 입력", laterTurnCount: laterTurnCount))))
        #expect(await waitUntil { streams.calls.waitingCount == 1 && store.state.isGenerating })
    }

    private func edited(_ id: Int64) -> ChatTurn {
        ChatTurn(id: id, userInput: "고친 입력", aiOutput: "새 응답", choices: ["새 선택"], reachedEnding: nil)
    }

    private func turnIds(_ items: [ChatTranscriptItem]) -> [String] {
        items.compactMap { item in
            switch item {
            case .turn, .editor, .response, .generation: item.id
            default: nil
            }
        }
    }

    // MARK: 편집기

    @Test("입력 수정 버튼은 클릭을 세고 그 턴 자리에 원래 입력으로 편집기를 열며 취소하면 원래 입력을 보인다")
    func openAndCancel() async {
        let (store, _) = await opened()
        store.send(.turn(.edit(turnId: 2)))
        #expect(await waitUntil { store.state.editing == ChatTurnEditing(turnId: 2, draft: "입력 2") })
        #expect(analytics.names.last == "client_chat_editButton_clicked")
        #expect(turnIds(store.state.transcript) == ["turn-1", "turn-2", "response-2", "turn-3"])
        #expect(store.state.transcript.contains(.editor(turn(2))))

        store.send(.turn(.cancelEdit))
        #expect(await waitUntil { store.state.editing == nil })
        #expect(store.state.transcript.contains(.turn(turn(2))))
        #expect(streams.requests.isEmpty)
    }

    @Test("공백만 있거나 원래 입력과 같으면 확인 창을 열지 않는다")
    func unchangedDraft() async {
        let (store, effects) = await opened()
        store.send(.turn(.edit(turnId: 1)))
        for draft in ["   ", " 입력 1\n"] {
            store.send(.turn(.editDraft(turnId: 1, text: draft)))
            store.send(.turn(.submitEdit))
        }
        // Intent는 차례로 처리하므로 뒤에 보낸 안내가 오면 앞의 보내기 처리도 끝났습니다.
        store.send(.composer(.lockedInputTapped))
        #expect(await waitUntil { effects.received == [.inputLocked] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.pendingTurnConfirmation == nil)
        #expect(store.state.editing?.draft == " 입력 1\n")
    }

    @Test("확인 창은 뒤에 이어진 턴 수를, 마지막 턴이면 응답이 바뀐다는 것을 싣고 입력은 앞뒤 공백을 뺀다")
    func confirmationCopy() async {
        let (store, _) = await opened()
        await submit(store, turnId: 1)
        #expect(store.state.pendingTurnConfirmation == .edit(turnId: 1, userInput: "고친 입력", laterTurnCount: 2))
        store.send(.turn(.cancelConfirmation))
        #expect(await waitUntil { store.state.pendingTurnConfirmation == nil })
        // 확인 창을 닫으면 편집기로 돌아갑니다.
        #expect(store.state.editing == ChatTurnEditing(turnId: 1, draft: "  고친 입력 "))

        await submit(store, turnId: 3)
        #expect(store.state.pendingTurnConfirmation == .edit(turnId: 3, userInput: "고친 입력", laterTurnCount: 0))
        #expect(store.state.editing?.turnId == 3)
        #expect(streams.requests.isEmpty)
    }

    @Test("생성 중에는 편집기를 열지 않는다")
    func lockedWhileGenerating() async {
        let (store, effects) = await opened()
        await confirmEdit(store)
        store.send(.turn(.edit(turnId: 1)))
        store.send(.composer(.lockedInputTapped))
        #expect(await waitUntil { effects.received == [.inputLocked] })
        #expect(analytics.names.filter { $0 == "client_chat_editButton_clicked" }.count == 1)
        #expect(streams.requests.count == 1)
    }

    // MARK: 진행과 결과

    @Test("확정하면 고친 턴 자리에 진행 블록을 두고 뒤 턴을 숨긴 뒤 새 턴으로 바꾸고 편집을 비운다")
    func editAndConfirm() async {
        let (store, effects) = await opened()
        await confirmEdit(store)
        #expect(streams.requests == [.edit(turnId: 1, userInput: "고친 입력", realtimeImage: false)])
        #expect(store.state.generation?.kind == .edit(turnId: 1))
        #expect(store.state.generation?.userInput == "고친 입력")
        #expect(turnIds(store.state.transcript) == ["generation"])
        #expect(!store.state.transcript.contains { if case .suggestions = $0 { true } else { false } })
        #expect(store.state.sentCount == 0)

        await streams.emit(.started(generationId: "g"))
        streams.calls.resolve(.success(.completed))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [edited(4)])))
        #expect(await waitUntil { !store.state.isGenerating })
        #expect(store.state.editing == nil)
        #expect(turnIds(store.state.transcript) == ["turn-4"])
        #expect(effects.received.isEmpty)
    }

    // MARK: 아래 입력 영역

    @Test("편집기를 열면 입력 영역을 숨기고 취소하면 다시 보인다")
    func composerReturnsOnCancel() async {
        let (store, _) = await opened()
        #expect(!store.state.isEditorOpen)
        store.send(.turn(.edit(turnId: 2)))
        #expect(await waitUntil { store.state.isEditorOpen })
        store.send(.turn(.cancelEdit))
        #expect(await waitUntil { !store.state.isEditorOpen })
    }

    @Test("고친 입력을 보내면 응답을 만드는 동안과 끝난 뒤 모두 입력 영역이 보인다")
    func composerReturnsWhileAndAfterEditStream() async {
        let (store, _) = await opened()
        await submit(store)
        // 확인 창이 떠 있는 동안은 아직 고치는 중입니다.
        #expect(store.state.isEditorOpen)
        store.send(.turn(.confirm(.edit(turnId: 1, userInput: "고친 입력", laterTurnCount: 2))))
        #expect(await waitUntil { streams.calls.waitingCount == 1 && store.state.isGenerating })
        #expect(!store.state.isEditorOpen)
        await streams.emit(.started(generationId: "g"))
        await streams.emit(.token("새로 쓰던"))
        await store.awaitDispatchedEvents()
        #expect(!store.state.isEditorOpen)
        streams.calls.resolve(.success(.completed))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [edited(4)])))
        #expect(await waitUntil { !store.state.isGenerating })
        #expect(!store.state.isEditorOpen)
    }

    @Test("수정 응답이 실패하면 편집기가 고치던 입력으로 돌아와 입력 영역은 다시 숨는다")
    func editorReturnsOnFailure() async {
        let (store, effects) = await opened()
        await confirmEdit(store)
        #expect(!store.state.isEditorOpen)
        streams.calls.resolve(.success(.failed))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(Self.threeTurns))
        #expect(await waitUntil { effects.received == [.streamFailed] })
        await store.awaitDispatchedEvents()
        #expect(store.state.isEditorOpen)
        store.send(.turn(.cancelEdit))
        #expect(await waitUntil { !store.state.isEditorOpen })
    }

    @Test("명시적 실패는 숨긴 턴과 고치던 입력을 되살리고 실패를 알린다")
    func failureRestoresEditor() async {
        let (store, effects) = await opened()
        await confirmEdit(store)
        await streams.emit(.token("새로 쓰던"))
        streams.calls.resolve(.success(.failed))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(Self.threeTurns))
        #expect(await waitUntil { effects.received == [.streamFailed] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(!store.state.isGenerating)
        #expect(store.state.editing == ChatTurnEditing(turnId: 1, draft: "  고친 입력 "))
        #expect(turnIds(store.state.transcript) == ["turn-1", "response-1", "turn-2", "turn-3"])
    }

    @Test("402는 상세를 읽지 않고 숨긴 턴과 고치던 입력을 둔 채 이프 부족 시트를 연다")
    func serverShortage() async {
        let (store, effects) = await opened()
        await confirmEdit(store)
        streams.calls.resolve(.success(.rejected(status: 402, error: .server(status: 402, code: nil, requestId: nil))))
        #expect(await waitUntil { store.state.shortage.isPresented })
        #expect(effects.received.isEmpty)
        #expect(!store.state.isGenerating)
        #expect(store.state.editing?.turnId == 1)
        #expect(turnIds(store.state.transcript) == ["turn-1", "response-1", "turn-2", "turn-3"])
        #expect(details.calls.callCount == 1)
    }

    @Test("결과를 모를 때 대상 턴이 상세에서 사라졌으면 알리지 않고 완료한다")
    func unknownTargetGone() async {
        let (store, effects) = await opened()
        await confirmEdit(store)
        streams.calls.resolve(.success(.unreachable))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [edited(4)])))
        #expect(await waitUntil { !store.state.isGenerating })
        #expect(store.state.editing == nil)
        #expect(effects.received.isEmpty)
    }

    @Test("결과를 모를 때 대상 턴이 남아 있으면 실패를 알리고 고치던 입력을 되살린다")
    func unknownTargetRemains() async {
        let (store, effects) = await opened()
        await confirmEdit(store)
        streams.calls.resolve(.success(.unreachable))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(Self.threeTurns))
        #expect(await waitUntil { effects.received == [.streamFailed] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.editing?.turnId == 1)
        #expect(store.state.transcript.contains(.editor(turn(1))))
    }

    @Test("서버가 입력 수정을 만들고 있는 방에 들어오면 대상 턴 자리에서 이어받고 뒤 턴은 숨긴다")
    func reentryResumesEdit() async {
        let generating = GeneratingTurn(kind: .edit, userInput: "고친 입력", targetTurnId: 2, generationId: "g9")
        let (store, _) = await opened(chatDetail(turns: [turn(1), turn(2), turn(3)], generating: generating))
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        #expect(streams.requests == [.reconnect(generationId: "g9")])
        await store.awaitDispatchedEvents()
        #expect(store.state.generation?.kind == .edit(turnId: 2))
        #expect(turnIds(store.state.transcript) == ["turn-1", "generation"])
    }

    @Test("확인 알림창은 뒤 턴이 있으면 사라질 턴 수와 파괴 역할, 마지막 턴이면 응답 교체 안내와 기본 역할이다")
    func confirmationAlertCopy() {
        let later = ChatTurnConfirmationCopy(.edit(turnId: 1, userInput: "고친 입력", laterTurnCount: 2))
        #expect(later.title == ChatText.editConfirmTitle)
        #expect(later.message == ChatText.editLaterTurns(2))
        #expect(later.message.contains("2턴"))
        #expect(later.confirm == ChatText.editConfirm)
        #expect(later.isDestructive)
        let last = ChatTurnConfirmationCopy(.edit(turnId: 3, userInput: "고친 입력", laterTurnCount: 0))
        #expect(last.message == ChatText.responseReplaced)
        #expect(!last.isDestructive)
        #expect(!ChatTurnConfirmationCopy(.regenerate(turnId: 3)).isDestructive)
    }

    @Test("다른 턴의 편집기가 늦게 보낸 입력은 지금 편집을 덮지 않는다")
    func staleDraftIgnored() async {
        let (store, effects) = await opened()
        store.send(.turn(.edit(turnId: 2)))
        store.send(.turn(.editDraft(turnId: 1, text: "늦게 온 입력")))
        store.send(.composer(.lockedInputTapped))
        #expect(await waitUntil { effects.received == [.inputLocked] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.editing == ChatTurnEditing(turnId: 2, draft: "입력 2"))
    }

    // MARK: 편집 상태

    @Test("대상 턴이 상세에서 사라지면 편집을 비우고, 상세가 없을 때는 남긴다")
    func dropsEditingWhenTargetGone() {
        var state = ChatRoomState()
        state.detail = Self.threeTurns
        state.editing = ChatTurnEditing(turnId: 2, draft: "고치던")
        let roomFailed = ChatRoomStore.reduce(state, .generation(.roomFailed))
        #expect(roomFailed.editing?.turnId == 2)
        let replaced = ChatRoomStore.reduce(state, .choicesLoaded(chatDetail(turns: [turn(1), edited(4)])))
        #expect(replaced.editing == nil)
    }
}
