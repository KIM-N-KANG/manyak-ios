import Foundation

/// 이프 내역 한 줄입니다. 사유 라벨, 부호와 날짜 문구는 표시할 때 붙입니다.
public struct CreditTransaction: Equatable, Sendable {
    public let type: CreditTransactionType
    public let reason: CreditTransactionReason
    /// 절대값입니다. 부호는 `type`이 정합니다.
    public let amount: Int
    /// 대상 스토리 제목입니다. 보상, 만료, 회수 행이거나 스토리를 읽을 수 없으면 `nil`입니다.
    public let title: String?
    /// 원장 기록 시각입니다. 만료 행에서는 만료 시각이 아니라 회수를 기록한 시각입니다.
    public let createdAt: Date
    /// 획득 행은 그 적립분의 만료 예정 시각, 만료 행은 실제 만료 시각입니다.
    public let expiresAt: Date?

    public init(
        type: CreditTransactionType,
        reason: CreditTransactionReason,
        amount: Int,
        title: String?,
        createdAt: Date,
        expiresAt: Date?
    ) {
        self.type = type
        self.reason = reason
        self.amount = abs(amount)
        self.title = title
        self.createdAt = createdAt
        self.expiresAt = expiresAt
    }
}

/// 서버가 사유를 접어 내려주는 분류입니다. 원시 값은 서버 문자열입니다.
public enum CreditTransactionType: String, Equatable, Sendable {
    case earn = "EARN"
    case spend = "SPEND"
    case expire = "EXPIRE"
}

/// 원장 사유입니다. 원시 값은 서버 문자열이고, 서버가 사유를 늘려도 목록이 실패하지 않도록 모르는 값은 `unknown`입니다.
public enum CreditTransactionReason: String, Equatable, Sendable {
    case signupReward = "SIGNUP_REWARD"
    case attendanceReward = "ATTENDANCE_REWARD"
    case inviteReward = "INVITE_REWARD"
    case refund = "REFUND"
    case storyCreation = "STORY_CREATION"
    case chatTurn = "CHAT_TURN"
    case chatImage = "CHAT_IMAGE"
    case expire = "EXPIRE"
    case purchase = "PURCHASE"
    case purchaseReversal = "PURCHASE_REVERSAL"
    case unknown

    public init(serverValue: String) {
        self = Self(rawValue: serverValue).flatMap { $0 == .unknown ? nil : $0 } ?? .unknown
    }
}

/// 다음 페이지를 가리키는 서버 커서입니다. 불투명 문자열이라 해석하거나 조립하지 않고 받은 그대로 돌려줍니다.
public struct CreditHistoryCursor: Equatable, Sendable {
    public let value: String

    public init(_ value: String) {
        self.value = value
    }
}

/// 최신순 한 페이지입니다. `nextCursor`가 `nil`이면 마지막 페이지입니다.
public struct CreditTransactionPage: Equatable, Sendable {
    public let items: [CreditTransaction]
    public let nextCursor: CreditHistoryCursor?

    public init(items: [CreditTransaction], nextCursor: CreditHistoryCursor?) {
        self.items = items
        self.nextCursor = nextCursor
    }
}
