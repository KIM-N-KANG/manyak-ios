import ManyakCommon
import Testing

@testable import ManyakChat

@Suite("채팅 턴 비용")
struct ChatTurnCostTests {
    private let lite = ChatModel(code: "LITE", name: "라이트", turnCost: 10)
    private let aurora = ChatModel(code: "AURORA", name: "오로라", turnCost: 30, promotionTurnCost: 20)

    @Test("정가는 턴 가격과 켠 이미지 비용의 합이고 남은 체험 항목은 0으로 센다")
    func applied() {
        let off = ChatTurnCost(model: lite, policy: .chatSample, trials: .remaining, realtimeImage: false)
        #expect(off.full == 10 && off.applied == 0)
        let on = ChatTurnCost(model: lite, policy: .chatSample, trials: .exhausted, realtimeImage: true)
        #expect(on.full == 15 && on.applied == 15)
    }

    @Test("턴 체험은 체험 모델에만 적용하고 할인 중이면 할인가를 낸다")
    func trialModelOnly() {
        let cost = ChatTurnCost(model: aurora, policy: .chatSample, trials: .remaining, realtimeImage: false)
        // 정가는 모델 가격이고 할인가는 적용가라 비용 표시에서 정가에 취소선을 긋습니다.
        #expect(cost.full == 30 && cost.applied == 20)
        #expect(cost.turn.isDiscounted && cost.turn.remainingTrial == nil)
        // 체험 모델이 아니고 이미지를 끄면 체험을 몰라도 확정합니다.
        #expect(ChatTurnCost(model: aurora, policy: nil, trials: nil, realtimeImage: false).applied == 20)
        // 할인으로 0이 된 체험 모델 턴은 체험 값 없이도 무료로 확정합니다.
        let freeLite = ChatModel(code: "LITE", name: "라이트", turnCost: 10, promotionTurnCost: 0)
        #expect(ChatTurnCost(model: freeLite, policy: nil, trials: nil, realtimeImage: false).applied == 0)
    }

    @Test("체험이 남은 항목은 남은 사용량을 싣고 다 쓴 항목은 싣지 않는다")
    func remainingTrial() {
        let cost = ChatTurnCost(model: lite, policy: .chatSample, trials: .remaining, realtimeImage: true)
        #expect(cost.turn.remainingTrial == TrialUsage(used: 0, limit: 3))
        #expect(cost.image?.remainingTrial == TrialUsage(used: 0, limit: 3))
        #expect(cost.image?.full == 5 && cost.image?.applied == 0)
        let exhausted = ChatTurnCost(model: lite, policy: .chatSample, trials: .exhausted, realtimeImage: true)
        #expect(exhausted.turn.remainingTrial == nil && !exhausted.turn.isDiscounted)
    }

    @Test("필요한 값이 하나라도 없으면 금액을 확정하지 않는다")
    func unknown() {
        #expect(ChatTurnCost(model: nil, policy: .chatSample, trials: .remaining, realtimeImage: false).full == nil)
        let unpriced = ChatTurnCost(
            model: ChatModel(code: "LITE", name: "라이트"),
            policy: .chatSample,
            trials: .remaining,
            realtimeImage: false
        )
        #expect(unpriced.full == nil && unpriced.applied == nil)
        #expect(ChatTurnCost(model: lite, policy: nil, trials: .remaining, realtimeImage: true).full == nil)
        #expect(ChatTurnCost(model: lite, policy: .chatSample, trials: nil, realtimeImage: false).applied == nil)
    }
}

extension CreditPolicy {
    /// 실시간 이미지 비용 5인 정책입니다.
    static let chatSample = CreditPolicy(
        signupReward: 100,
        inviteReward: 50,
        inviteMonthlyCap: 5,
        attendanceReward: 10,
        storyCreationCost: 250,
        chatImageCost: 5
    )
}

extension Trials {
    static let exhausted = Trials(
        chatTurn: TrialUsage(used: 3, limit: 3),
        chatImage: TrialUsage(used: 3, limit: 3),
        storyCreation: TrialUsage(used: 1, limit: 1),
        storylineGeneration: TrialUsage(used: 1, limit: 1)
    )
    static let remaining = Trials(
        chatTurn: TrialUsage(used: 0, limit: 3),
        chatImage: TrialUsage(used: 0, limit: 3),
        storyCreation: TrialUsage(used: 0, limit: 1),
        storylineGeneration: TrialUsage(used: 0, limit: 1)
    )
}
