import ManyakCommon

/// 내 초대 코드와 이번 달 보상 횟수입니다. 셋 다 있어야 횟수 줄을 보입니다.
public struct InviteInfo: Equatable, Sendable {
    public let code: String?
    public let monthlyRewardCount: Int?
    public let monthlyRewardLimit: Int?

    public init(code: String?, monthlyRewardCount: Int?, monthlyRewardLimit: Int?) {
        self.code = code
        self.monthlyRewardCount = monthlyRewardCount
        self.monthlyRewardLimit = monthlyRewardLimit
    }
}

/// 받은 초대 코드 등록의 결과입니다. 제출자가 이번 달 상한이면 `amount`가 0인 성공입니다.
public struct InviteRedemption: Equatable, Sendable {
    public let amount: Int

    public init(amount: Int) {
        self.amount = amount
    }
}

/// 초대 코드 등록 실패의 사유입니다. 화면 문구와 분석 `error_type`을 정합니다.
public enum InviteRedeemFailure: Error, Equatable, Sendable {
    case empty
    case notFound
    case selfCode
    case alreadyRedeemed
    case failed(DomainError)

    init(_ error: DomainError) {
        switch error {
        case .server(400, _, _), .server(404, _, _): self = .notFound
        case .server(409, "INVITE_SELF_CODE", _): self = .selfCode
        case .server(409, "INVITE_ALREADY_REDEEMED", _): self = .alreadyRedeemed
        default: self = .failed(error)
        }
    }
}
