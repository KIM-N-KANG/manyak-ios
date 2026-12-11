import Foundation
import ManyakAnalytics
import ManyakCommon

/// 턴에 붙은 조작입니다.
public enum ChatTurnIntent: Sendable {
    /// 마지막 턴 응답 아래의 다시 생성 버튼입니다. 이프가 모자란 것을 알면 확인 없이 이프 부족을 알립니다.
    case regenerate(turnId: Int64)
    /// 사용자 입력의 입력 수정 버튼입니다. 그 턴 자리에 원래 입력을 채운 편집기를 엽니다.
    case edit(turnId: Int64)
    /// 고치던 입력입니다. 사라지는 편집기가 늦게 보낸 입력이 다른 턴의 편집을 덮지 않게 턴을 싣습니다.
    case editDraft(turnId: Int64, text: String)
    /// 편집기의 취소입니다. 요청 없이 원래 입력을 보입니다.
    case cancelEdit
    /// 편집기의 보내기입니다. 보낼 수 있으면 확인 창을 엽니다.
    case submitEdit
    /// AI 응답 아래의 여기서 새 채팅 버튼입니다. 그 턴까지 복사한 새 채팅을 만들지 확인 창을 엽니다.
    case fork(turnId: Int64)
    /// 확인 창의 확정입니다. 확인창이 닫히며 보내는 취소와 순서가 바뀌어도 되도록 대상을 싣습니다.
    case confirm(ChatTurnConfirmation)
    case cancelConfirmation
}

/// 확인 중인 턴 조작입니다.
public enum ChatTurnConfirmation: Equatable, Sendable {
    /// 마지막 턴의 응답을 다시 만듭니다. 사용자 입력은 그대로 둡니다.
    case regenerate(turnId: Int64)
    /// 고친 입력(앞뒤 공백을 뺌)으로 그 턴부터 새 턴 하나를 만듭니다. 뒤에 이어진 턴 수만큼 사라진다고 알립니다.
    case edit(turnId: Int64, userInput: String, laterTurnCount: Int)
    /// 그 턴의 응답까지 복사한 새 채팅을 만들어 지금 방 자리에 엽니다. 지금 채팅의 내용은 바뀌지 않습니다.
    case fork(turnId: Int64)
}

/// 사용자 입력을 그 자리에서 고치는 중인 턴과 고치던 입력입니다.
public struct ChatTurnEditing: Equatable, Sendable {
    let turnId: Int64
    var draft: String

    /// 공백만 있거나 원래 입력과 같으면 보내지 않습니다. 생성 중인지는 부르는 쪽이 따로 봅니다.
    func canSubmit(original: String) -> Bool {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed != original.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension ChatRoomStore {
    func handleTurn(_ intent: ChatTurnIntent) async {
        switch intent {
        case .regenerate(let turnId):
            await requestRegenerate(turnId: turnId)
        case .edit(let turnId):
            await openEditor(turnId: turnId)
        case .editDraft(let turnId, let text):
            dispatch(.editDraftChanged(turnId: turnId, text: text))
        case .cancelEdit:
            dispatch(.editingChanged(nil))
        case .submitEdit:
            await submitEdit()
        case .fork(let turnId):
            await requestFork(turnId: turnId)
        case .confirm(let confirmation):
            await confirmTurn(confirmation)
        case .cancelConfirmation:
            dispatch(.turnConfirmationChanged(nil))
        }
    }

    // MARK: 재생성

    /// 클릭은 확인 창을 열기 전에 셉니다. 확인 창을 닫아도 버튼을 누른 것입니다.
    private func requestRegenerate(turnId: Int64) async {
        await awaitDispatchedEvents()
        // 화면이 본 마지막 턴과 지금 마지막 턴이 다르면 낡은 클릭입니다.
        guard let detail = state.detail, state.regenerableTurnId == turnId else { return }
        analytics.track(.chatRegenerateButtonClicked(chatId: chatId, turnNumber: detail.turns.count))
        guard canConfirmGeneration() else { return }
        dispatch(.turnConfirmationChanged(.regenerate(turnId: turnId)))
    }

    private func confirmTurn(_ confirmation: ChatTurnConfirmation) async {
        // 알림창이 닫히며 보낸 취소가 먼저 와도 확정은 실린 대상으로 진행합니다.
        // 연타로 두 번 들어온 확정은 시작 조건(마지막 턴, 생성 중 아님)이 막습니다.
        dispatch(.turnConfirmationChanged(nil))
        await awaitDispatchedEvents()
        switch confirmation {
        case .regenerate(let turnId):
            regenerate(turnId: turnId)
        case .edit(let turnId, let userInput, _):
            edit(turnId: turnId, userInput: userInput)
        case .fork(let turnId):
            fork(turnId: turnId)
        }
    }

    nonisolated static func reduceTurn(_ state: inout ChatRoomState, _ event: ChatRoomEvent) {
        switch event {
        case .turnConfirmationChanged(let confirmation):
            state.pendingTurnConfirmation = confirmation
        case .editingChanged(let editing):
            state.editing = editing
        case .editDraftChanged(let turnId, let text):
            guard state.editing?.turnId == turnId else { return }
            state.editing?.draft = text
        case .forkChanged(let inProgress):
            state.isForking = inProgress
        default:
            break
        }
    }

    /// 사용자 입력은 다시 보내지 않고 쓰던 입력칸도 건드리지 않습니다. 응답 자리에 진행 블록을 둡니다.
    private func regenerate(turnId: Int64) {
        guard let detail = state.detail, state.regenerableTurnId == turnId, !state.isLocked,
            !isRunning(Work.generation)
        else { return }
        cancel(Work.choices)
        let realtimeImage = state.realtimeImageEnabled
        let kind = ChatGenerationView.Kind.regenerate(turnId: turnId)
        let context = ChatGenerationContext(
            kind: kind,
            baseTurnCount: detail.turns.count,
            restoring: nil,
            filled: nil,
            turnNumber: ChatGenerationContext.turnNumber(of: kind, in: detail)
        )
        startGeneration(
            ChatGenerationView(kind: kind, userInput: nil, realtimeImage: realtimeImage),
            first: .regenerate(turnId: turnId, realtimeImage: realtimeImage),
            context: context
        )
    }

    // MARK: 입력 수정

    /// 클릭은 편집기를 여는 순간 셉니다. 다른 턴을 고치던 중이면 그 편집을 버리고 이 턴을 엽니다.
    private func openEditor(turnId: Int64) async {
        await awaitDispatchedEvents()
        guard !state.isLocked, !isRunning(Work.generation), let detail = state.detail,
            let index = detail.turns.firstIndex(where: { $0.id == turnId }), !detail.turns[index].userInput.isBlank
        else { return }
        analytics.track(.chatEditButtonClicked(chatId: chatId, turnNumber: index + 1))
        dispatch(.editingChanged(ChatTurnEditing(turnId: turnId, draft: detail.turns[index].userInput)))
    }

    private func submitEdit() async {
        await awaitDispatchedEvents()
        guard let editing = state.editing, let detail = state.detail,
            let index = detail.turns.firstIndex(where: { $0.id == editing.turnId }),
            editing.canSubmit(original: detail.turns[index].userInput), canConfirmGeneration()
        else { return }
        let confirmation = ChatTurnConfirmation.edit(
            turnId: editing.turnId,
            userInput: editing.draft.trimmingCharacters(in: .whitespacesAndNewlines),
            laterTurnCount: detail.turns.count - 1 - index
        )
        dispatch(.turnConfirmationChanged(confirmation))
    }

    /// 고친 턴 자리에 진행 블록을 두고 뒤 턴은 숨깁니다. 편집은 남겨 실패와 거절에 고치던 입력을 다시 보입니다.
    private func edit(turnId: Int64, userInput: String) {
        guard let detail = state.detail, let index = detail.turns.firstIndex(where: { $0.id == turnId }),
            !state.isLocked, !isRunning(Work.generation)
        else { return }
        cancel(Work.choices)
        let realtimeImage = state.realtimeImageEnabled
        let kind = ChatGenerationView.Kind.edit(turnId: turnId)
        let context = ChatGenerationContext(
            kind: kind,
            baseTurnCount: detail.turns.count,
            restoring: nil,
            filled: nil,
            turnNumber: index + 1
        )
        startGeneration(
            ChatGenerationView(kind: kind, userInput: userInput, realtimeImage: realtimeImage),
            first: .edit(turnId: turnId, userInput: userInput, realtimeImage: realtimeImage),
            context: context
        )
    }

    // MARK: 포크

    /// 클릭은 확인 창을 열기 전에 셉니다.
    private func requestFork(turnId: Int64) async {
        await awaitDispatchedEvents()
        guard canFork, let index = forkableIndex(of: turnId) else { return }
        analytics.track(.chatForkButtonClicked(chatId: chatId, turnNumber: index + 1))
        dispatch(.turnConfirmationChanged(.fork(turnId: turnId)))
    }

    /// 성공하면 이 방이 새 방으로 바뀌므로 새 채팅처럼 잠금을 풀지 않습니다.
    private func fork(turnId: Int64) {
        guard canFork, forkableIndex(of: turnId) != nil else { return }
        let actions = menuServices.actions
        let chatId = chatId
        let started = launch(Work.fork) { output throws(CancellationError) in
            switch try await actions.forkChat(chatId: chatId, turnId: turnId) {
            case .success(let forkedChatId):
                await output.emit(.openChat(chatId: forkedChatId))
            case .failure:
                await output.send(.forkChanged(inProgress: false))
                await output.emit(.forkFailed)
            }
        }
        if started { dispatch(.forkChanged(inProgress: true)) }
    }

    private var canFork: Bool {
        !state.isForkLocked && !isRunning(Work.generation)
    }

    /// 응답이 있는 확정 턴의 위치입니다. 엔딩에 닿은 턴도 포크할 수 있습니다.
    private func forkableIndex(of turnId: Int64) -> Int? {
        guard let turns = state.detail?.turns, let index = turns.firstIndex(where: { $0.id == turnId }),
            !turns[index].aiOutput.isBlank
        else { return nil }
        return index
    }

    // MARK: 확인 전 점검

    /// 이프를 쓰는 생성의 확인 창을 열어도 되는지입니다. 잠긴 동안은 버리고, 이프가 확실히 모자라면 확인 없이
    /// 이프 부족을 알립니다. 확인한 뒤에 모자란다고 알리면 조작 하나를 헛되이 시킵니다.
    private func canConfirmGeneration() -> Bool {
        guard !state.isLocked, !isRunning(Work.generation) else { return false }
        if isKnownCreditShort {
            openCreditShortage()
            return false
        }
        return true
    }

    /// 아는 잔액이 이번 턴 비용에 못 미치는지입니다. 잔액, 정책, 체험이나 모델 가격 가운데 하나라도 모르면 막지 않습니다.
    /// 판단은 서버 몫이고 여기서 막는 것은 확실히 모자랄 때 왕복을 줄이는 것뿐입니다.
    var isKnownCreditShort: Bool {
        guard let balance = credits.memberCredit?.balance, let required = nextTurnCost.applied else { return false }
        return balance < required
    }
}

extension ChatRoomState {
    /// 포크나 새 채팅이 이 방을 새 방으로 바꾸는 중입니다.
    var isChangingRoom: Bool {
        isForking || menu.isStartingNewChat
    }

    /// 입력, 전송과 턴 조작을 잠급니다. 방을 바꾸는 중에 새 턴을 시작하면 방이 바뀌며 받던 응답과 쓰던 입력이 화면에서
    /// 사라집니다.
    var isLocked: Bool {
        isGenerating || isChangingRoom
    }

    /// 포크 버튼을 잠급니다. 방을 바꾸거나 지우는 요청이 겹치면 어느 방이 남을지 정할 수 없습니다.
    var isForkLocked: Bool {
        isLocked || menu.isDeleting
    }

    /// 고치던 턴이 상세에서 사라졌으면 편집을 비웁니다. 수정이 끝나면 서버가 그 턴을 새 턴으로 바꾸므로 여기서 함께 비워집니다.
    /// 방 오류로 상세가 없을 때는 판정하지 않습니다.
    mutating func dropEditingIfTargetGone() {
        guard let editing, let detail, !detail.turns.contains(where: { $0.id == editing.turnId }) else { return }
        self.editing = nil
    }
}
