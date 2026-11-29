import UserNotifications

/// 시스템 알림 센터의 권한입니다. 표시가 허용인지만 판정합니다.
public struct SystemNotificationAuthorization: NotificationAuthorizing {
    public init() {}

    public func authorization() async -> NotificationAuthorization {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: .notDetermined
        case .denied: .denied
        case .authorized, .provisional, .ephemeral: .authorized
        // 모르는 상태를 허용으로 보면 꺼짐 안내와 광고 재질문 판정이 틀어집니다.
        @unknown default: .denied
        }
    }

    public func requestAuthorization() async -> Bool {
        // 앱 아이콘 배지는 첫 출시에서 쓰지 않아 요청하지 않습니다.
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }
}
