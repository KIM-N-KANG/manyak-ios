import ManyakCommon

/// 턴 하나의 비용입니다. 고른 모델의 턴 가격에 실시간 이미지를 켰으면 이미지 비용을 더합니다.
///
/// 필요한 값을 하나라도 받지 못했으면 금액을 확정하지 않습니다. 대신 쓸 가격을 앱이 두지 않습니다.
struct ChatTurnCost: Equatable, Sendable {
    /// 턴 체험이 적용되는 유일한 모델 코드입니다. 다른 모델은 체험이 남아도 그 모델 가격을 냅니다.
    static let trialModelCode = "LITE"

    /// 체험 없이 낼 금액입니다.
    let full: Int?
    /// 남은 체험을 적용해 실제로 낼 금액입니다. 체험이 남은 항목은 0으로 셉니다.
    let applied: Int?

    init(model: ChatModel?, policy: CreditPolicy?, trials: Trials?, realtimeImage: Bool) {
        let imageCost = realtimeImage ? policy?.chatImageCost : 0
        guard let turnCost = model?.chargedTurnCost, let imageCost else {
            (full, applied) = (nil, nil)
            return
        }
        full = turnCost + imageCost
        // 적용되는 체험의 잔여만 요구합니다. 체험 모델이 아니고 이미지를 끈 턴은 체험 값 없이도 확정됩니다.
        // 체험은 내는 가격이 있는 턴에만 씁니다. 할인으로 0이 된 턴은 체험 없이 무료입니다.
        let turnTrialApplies = model?.code == Self.trialModelCode && turnCost > 0
        if trials == nil, turnTrialApplies || realtimeImage {
            applied = nil
            return
        }
        let turnFree = turnTrialApplies && trials?.chatTurn.isFree == true
        let imageFree = realtimeImage && trials?.chatImage.isFree == true
        applied = (turnFree ? 0 : turnCost) + (imageFree ? 0 : imageCost)
    }
}
