import Foundation

/// 이프 수치와 내역 줄의 문구입니다. 충전 화면의 내역 탭과 채팅 메뉴의 내역이 같은 문구를 씁니다.
public enum CreditText {
    /// 천 단위 구분입니다. 문구가 한국어 하나뿐이라 기기 지역 설정과 관계없이 한국어 규칙으로 끊습니다.
    public static func amount(_ value: Int) -> String {
        value.formatted(.number.grouping(.automatic).locale(Locale(identifier: "ko_KR")))
    }

    /// 다시 읽기 실패의 짧은 토스트입니다.
    public static var refreshFailed: String {
        String(localized: "credit_refresh_failed", bundle: .module)
    }
}

extension CreditTransaction {
    /// 부호와 색은 서버 분류만 보고 정합니다. 원장 금액의 부호로 다시 판단하지 않습니다.
    public var isEarned: Bool {
        type == .earn
    }

    public var reasonLabel: String {
        reason.label
    }

    /// 소모와 사용 취소는 어느 스토리인지가 정보라 제목이 없으면 지워진 스토리입니다. 그 밖의 사유는 줄이 없습니다.
    public var subtitle: String? {
        if let title { return title }
        guard type == .spend || reason == .refund else { return nil }
        return String(localized: "credit_history_deleted_story", bundle: .module)
    }

    /// 발생일 `YYYY-MM-DD`입니다. 기기 시간대, 달력과 지역 설정과 관계없이 KST 날짜입니다.
    public var createdDateText: String {
        SeoulDate.dayString(from: createdAt)
    }

    /// 만료 예정일이나 실제 만료일입니다. 없으면 `nil`입니다.
    public var expiryText: String? {
        expiresAt.map {
            String(
                format: String(localized: "credit_history_expires", bundle: .module),
                SeoulDate.dayString(from: $0)
            )
        }
    }

    /// 행의 날짜 줄입니다. 만료일이 있으면 발생일 옆에 이어 둡니다.
    public var dateLine: String {
        guard let expiryText else { return createdDateText }
        return String(
            format: String(localized: "credit_history_date_line", bundle: .module),
            createdDateText,
            expiryText
        )
    }

    /// 획득은 `+`, 소모와 소멸은 `-`를 붙인 절대값입니다.
    public var amountText: String {
        let key: String.LocalizationValue = isEarned ? "credit_history_amount_earned" : "credit_history_amount_spent"
        return String(format: String(localized: key, bundle: .module), CreditText.amount(amount))
    }
}

extension CreditTransactionReason {
    fileprivate var label: String {
        switch self {
        case .signupReward: String(localized: "credit_reason_signup", bundle: .module)
        case .attendanceReward: String(localized: "credit_reason_attendance", bundle: .module)
        case .inviteReward: String(localized: "credit_reason_invite", bundle: .module)
        case .refund: String(localized: "credit_reason_refund", bundle: .module)
        case .storyCreation: String(localized: "credit_reason_story_creation", bundle: .module)
        case .chatTurn: String(localized: "credit_reason_chat_turn", bundle: .module)
        case .chatImage: String(localized: "credit_reason_chat_image", bundle: .module)
        case .expire: String(localized: "credit_reason_expire", bundle: .module)
        case .purchase: String(localized: "credit_reason_purchase", bundle: .module)
        case .purchaseReversal: String(localized: "credit_reason_purchase_reversal", bundle: .module)
        case .unknown: String(localized: "credit_reason_unknown", bundle: .module)
        }
    }
}
