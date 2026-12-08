import ManyakCommon

/// 턴 하나의 비용입니다. 고른 모델의 턴 가격에 실시간 이미지를 켰으면 이미지 비용을 더합니다.
///
/// 정가는 모델 가격이고, 적용가는 회원에게 진행 중인 할인가와 남은 체험을 반영해 실제로 낼 금액입니다.
/// 필요한 값을 하나라도 받지 못했으면 그 금액을 확정하지 않습니다. 대신 쓸 가격을 앱이 두지 않습니다.
struct ChatTurnCost: Equatable, Sendable {
    /// 턴 체험이 적용되는 유일한 모델 코드입니다. 다른 모델은 체험이 남아도 그 모델 가격을 냅니다.
    static let trialModelCode = "LITE"

    /// AI 응답 항목입니다.
    let turn: ChatCostItem
    /// 실시간 이미지 항목입니다. 이미지를 껐으면 없습니다.
    let image: ChatCostItem?

    init(model: ChatModel?, policy: CreditPolicy?, trials: Trials?, realtimeImage: Bool) {
        turn = Self.turnItem(model: model, trials: trials)
        image =
            realtimeImage
            ? ChatCostItem(
                full: policy?.chatImageCost,
                charged: policy?.chatImageCost,
                trialApplies: true,
                trial: trials?.chatImage,
                trialsKnown: trials != nil
            ) : nil
    }

    /// 모델 시트의 턴 비용 배지처럼 이미지 없이 모델 가격만 셉니다.
    static func turnItem(model: ChatModel?, trials: Trials?) -> ChatCostItem {
        let charged = model?.chargedTurnCost
        // 체험은 내는 가격이 있는 턴에만 씁니다. 할인으로 0이 된 턴은 체험 없이 무료입니다.
        let trialApplies = model?.code == trialModelCode && (charged ?? 0) > 0
        return ChatCostItem(
            full: model?.turnCost,
            charged: charged,
            trialApplies: trialApplies,
            trial: trials?.chatTurn,
            trialsKnown: trials != nil
        )
    }

    /// 체험 없이 모델 가격으로 낼 금액입니다.
    var full: Int? {
        sum(\.full)
    }

    /// 할인과 남은 체험을 적용해 실제로 낼 금액입니다. 이프가 모자란지는 이 값으로 봅니다.
    var applied: Int? {
        sum(\.applied)
    }

    private func sum(_ value: KeyPath<ChatCostItem, Int?>) -> Int? {
        guard let turnValue = turn[keyPath: value] else { return nil }
        guard let image else { return turnValue }
        return image[keyPath: value].map { turnValue + $0 }
    }
}

/// 비용 항목 하나입니다.
struct ChatCostItem: Equatable, Sendable {
    /// 모델이나 정책의 가격입니다.
    let full: Int?
    /// 남은 체험까지 적용한 금액입니다. 체험이 남은 항목은 0입니다.
    let applied: Int?
    /// 이 항목에 적용되는 체험이 남았으면 그 사용량입니다. 비적용이거나 다 썼으면 없습니다.
    let remainingTrial: TrialUsage?

    init(full: Int?, charged: Int?, trialApplies: Bool, trial: TrialUsage?, trialsKnown: Bool) {
        self.full = full
        guard let charged else {
            (applied, remainingTrial) = (nil, nil)
            return
        }
        // 적용되는 체험의 잔여만 요구합니다. 체험이 적용되지 않으면 체험 값 없이도 확정합니다.
        guard trialApplies else {
            (applied, remainingTrial) = (charged, nil)
            return
        }
        guard trialsKnown, let trial else {
            (applied, remainingTrial) = (nil, nil)
            return
        }
        applied = trial.isFree ? 0 : charged
        remainingTrial = trial.isFree ? trial : nil
    }

    /// 적용가가 정가보다 작아 정가에 취소선을 긋습니다.
    var isDiscounted: Bool {
        guard let full, let applied else { return false }
        return applied < full
    }
}
