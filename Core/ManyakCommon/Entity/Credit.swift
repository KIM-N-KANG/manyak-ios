/// 서버가 정한 이프 적립과 소모 수치입니다. 받지 못했으면 값 전체가 `nil`이고 앱은 대신 쓸 금액을 두지 않습니다.
///
/// `chatTurnCost`는 모델별 가격으로 대체된 호환 필드라 받지 않습니다. 채팅 가격은 CHAT의 모델 목록이 정합니다.
public struct CreditPolicy: Equatable, Sendable {
    public let signupReward: Int
    /// 초대자와 제출자가 각각 받습니다.
    public let inviteReward: Int
    /// 초대자 몫 보상의 KST 월 적립 횟수입니다. 금액 상한이 아닙니다.
    public let inviteMonthlyCap: Int
    public let attendanceReward: Int
    /// 간편 제작의 정가입니다. 회원 체험을 다 쓴 뒤 적용합니다.
    public let storyCreationCost: Int
    /// 실시간 이미지의 정가입니다. 0이면 체험을 다 써도 무료입니다.
    public let chatImageCost: Int

    public init(
        signupReward: Int,
        inviteReward: Int,
        inviteMonthlyCap: Int,
        attendanceReward: Int,
        storyCreationCost: Int,
        chatImageCost: Int
    ) {
        self.signupReward = signupReward
        self.inviteReward = inviteReward
        self.inviteMonthlyCap = inviteMonthlyCap
        self.attendanceReward = attendanceReward
        self.storyCreationCost = storyCreationCost
        self.chatImageCost = chatImageCost
    }
}

/// 체험 항목 하나의 사용량입니다. `limit`이 `nil`이면 무제한입니다.
///
/// 남은 횟수를 앱이 세지 않습니다. 소모 뒤 서버 값을 다시 읽습니다.
public struct TrialUsage: Equatable, Sendable {
    public let used: Int
    public let limit: Int?

    public init(used: Int, limit: Int?) {
        self.used = used
        self.limit = limit
    }

    /// 남은 횟수입니다. 무제한이면 `nil`이고 사용량이 한도를 넘어도 0 아래로 내려가지 않습니다.
    public var remaining: Int? {
        limit.map { max($0 - used, 0) }
    }

    /// 체험이 남아 이 항목이 무료인지입니다. 무제한도 무료입니다.
    public var isFree: Bool {
        remaining.map { $0 > 0 } ?? true
    }
}

/// 회원의 체험 사용량입니다. 조회 전이거나 로그아웃 정리 뒤에는 값 전체가 `nil`이라 적용가를 확정하지 않습니다.
public struct Trials: Equatable, Sendable {
    /// 회원은 `LITE` 턴에만 적용합니다. 모델별 계산은 CHAT이 합니다.
    public let chatTurn: TrialUsage
    public let chatImage: TrialUsage
    public let storyCreation: TrialUsage
    public let storylineGeneration: TrialUsage

    public init(
        chatTurn: TrialUsage,
        chatImage: TrialUsage,
        storyCreation: TrialUsage,
        storylineGeneration: TrialUsage
    ) {
        self.chatTurn = chatTurn
        self.chatImage = chatImage
        self.storyCreation = storyCreation
        self.storylineGeneration = storylineGeneration
    }
}

/// 회원 정보의 잔액과 오늘 출석 여부입니다. 출처는 세션 조회(`auth/me`)이고 내역을 합산해 만들지 않습니다.
public struct MemberCredit: Equatable, Sendable {
    public let balance: Int
    /// KST 자정 기준입니다.
    public let attendedToday: Bool

    public init(balance: Int, attendedToday: Bool) {
        self.balance = balance
        self.attendedToday = attendedToday
    }
}

/// 출석 요청의 성공 결과입니다. 오늘 이미 받았어도 서버는 성공으로 답합니다.
public enum AttendanceResult: Equatable, Sendable {
    case rewarded(amount: Int)
    case alreadyAttended
}

/// 유료 동작을 요청 전에 막을지 정합니다.
public enum CreditPrecheck {
    /// 잔액과 적용가를 모두 알고 잔액이 적을 때만 막습니다. 하나라도 모르면 요청을 보내 서버가 판정합니다.
    public static func blocks(balance: Int?, appliedCost: Int?) -> Bool {
        guard let balance, let appliedCost else { return false }
        return balance < appliedCost
    }
}
