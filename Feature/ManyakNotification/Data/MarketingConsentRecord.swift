import Foundation
import ManyakCommon

/// 광고 알림 재질문의 단계입니다. 회원 suite에 두고 로그아웃 정리에서 지웁니다.
///
/// 거절 0은 아직 묻지 않음, 1은 한 번 거절, 2는 닫힘(두 번 거절 또는 허용)입니다. 첫 거절 뒤에는 회원 화면이 처음
/// 그려지는 실행을 세어 세 번째부터 다시 묻습니다. 읽기 실패는 아직 묻지 않음으로 봅니다.
public struct MarketingConsentRecord: @unchecked Sendable, UserScopedStore {
    // UserDefaults는 문서상 여러 스레드에서 써도 안전하지만 SDK가 Sendable로 표시하지 않습니다.
    private let defaults: UserDefaults

    /// 출시 뒤 바꾸면 이미 답한 회원에게 다시 묻습니다.
    static let declinesKey = "notification.marketing_declines"
    static let entriesKey = "notification.marketing_entries_since_decline"
    static let repromptEntry = 3
    static let closed = 2

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public var storeName: String {
        "notification-marketing-consent"
    }

    /// 재질문 차례인 회원 화면 진입 한 번을 셉니다. 이번에 물을 차례면 `true`입니다.
    func claimEntry() -> Bool {
        let declines = defaults.integer(forKey: Self.declinesKey)
        switch declines {
        case 0:
            return true
        case 1:
            let entries = defaults.integer(forKey: Self.entriesKey) + 1
            defaults.set(entries, forKey: Self.entriesKey)
            return entries >= Self.repromptEntry
        default:
            return false
        }
    }

    func markDeclined() {
        let declines = defaults.integer(forKey: Self.declinesKey)
        defaults.set(min(declines + 1, Self.closed), forKey: Self.declinesKey)
        defaults.set(0, forKey: Self.entriesKey)
    }

    func markSettled() {
        defaults.set(Self.closed, forKey: Self.declinesKey)
        defaults.set(0, forKey: Self.entriesKey)
    }

    /// 값은 회원 suite에 있어 회원 suite 정리가 지웁니다. 지우지 못한 키가 남지 않게 여기서도 지웁니다.
    public func clearUserData() async -> Bool {
        defaults.removeObject(forKey: Self.declinesKey)
        defaults.removeObject(forKey: Self.entriesKey)
        return true
    }
}
