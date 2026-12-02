import Foundation
import ManyakAnalytics
import ManyakCommon

/// 턴에 붙은 조작입니다.
public enum ChatTurnIntent: Sendable {
    /// 마지막 턴 응답 아래의 다시 생성 버튼입니다. 이프가 모자란 것을 알면 확인 없이 이프 부족을 알립니다.
    case regenerate(turnId: Int64)
    /// 확인 창의 확정입니다. 확인창이 닫히며 보내는 취소와 순서가 바뀌어도 되도록 대상을 싣습니다.
    case confirm(ChatTurnConfirmation)
    case cancelConfirmation
}

/// 확인 중인 턴 조작입니다.
public enum ChatTurnConfirmation: Equatable, Sendable {
    /// 마지막 턴의 응답을 다시 만듭니다. 사용자 입력은 그대로 둡니다.
    case regenerate(turnId: Int64)
}

extension ChatRoomStore {
    func handleTurn(_ intent: ChatTurnIntent) async {
        switch intent {
        case .regenerate(let turnId):
            await requestRegenerate(turnId: turnId)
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
        await awaitDispatchedEvents()
        // 연타로 두 번 들어온 확정은 이미 닫힌 창의 것입니다.
        guard state.pendingTurnConfirmation == confirmation else { return }
        dispatch(.turnConfirmationChanged(nil))
        switch confirmation {
        case .regenerate(let turnId):
            regenerate(turnId: turnId)
        }
    }

    /// 사용자 입력은 다시 보내지 않고 쓰던 입력칸도 건드리지 않습니다. 응답 자리에 진행 블록을 둡니다.
    private func regenerate(turnId: Int64) {
        guard let detail = state.detail, state.regenerableTurnId == turnId, !state.isGenerating,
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

    // MARK: 확인 전 점검

    /// 이프를 쓰는 생성의 확인 창을 열어도 되는지입니다. 생성 중이면 버리고, 이프가 확실히 모자라면 확인 없이
    /// 이프 부족을 알립니다. 확인한 뒤에 모자란다고 알리면 조작 하나를 헛되이 시킵니다.
    private func canConfirmGeneration() -> Bool {
        guard !state.isGenerating, !isRunning(Work.generation) else { return false }
        if isKnownCreditShort {
            emit(.creditShortage)
            return false
        }
        return true
    }

    /// 아는 잔액이 이번 턴 비용에 못 미치는지입니다. 잔액, 정책, 체험이나 모델 가격 가운데 하나라도 모르면 막지 않습니다.
    /// 판단은 서버 몫이고 여기서 막는 것은 확실히 모자랄 때 왕복을 줄이는 것뿐입니다.
    private var isKnownCreditShort: Bool {
        let cost = ChatTurnCost(
            model: state.selectedModel,
            policy: policies?.policy,
            trials: trials?.trials,
            realtimeImage: state.realtimeImageEnabled
        )
        guard let balance = credits?.memberCredit?.balance, let required = cost.applied else { return false }
        return balance < required
    }
}
