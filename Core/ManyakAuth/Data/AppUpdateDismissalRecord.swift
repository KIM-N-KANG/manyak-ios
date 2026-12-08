import Foundation

// UserDefaults는 여러 스레드에서 써도 안전하지만 SDK가 Sendable로 표시하지 않습니다. 생성 뒤 참조를 바꾸지 않습니다.

/// 권장 업데이트 안내를 닫은 버전과 시각을 기기 suite에 둡니다. 로그아웃 정리 대상이 아닙니다.
public struct AppUpdateDismissalRecord: AppUpdateDismissals, @unchecked Sendable {
    /// 출시 뒤에는 바꾸지 않습니다. 바꾸면 이전 기록을 읽지 못해 닫은 안내가 다시 뜹니다.
    static let versionKey = "app_update_dismissed_version"
    static let dismissedAtKey = "app_update_dismissed_at"

    private let defaults: UserDefaults

    /// 기기 suite(`UserDefaultsSuites.device`)를 넘깁니다.
    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public func lastDismissal() -> AppUpdateDismissal? {
        guard
            let version = defaults.string(forKey: Self.versionKey).flatMap(AppVersion.init),
            let seconds = defaults.object(forKey: Self.dismissedAtKey) as? Double
        else { return nil }
        return AppUpdateDismissal(version: version, dismissedAt: Date(timeIntervalSince1970: seconds))
    }

    public func record(_ dismissal: AppUpdateDismissal) {
        defaults.set(dismissal.version.description, forKey: Self.versionKey)
        defaults.set(dismissal.dismissedAt.timeIntervalSince1970, forKey: Self.dismissedAtKey)
    }
}
