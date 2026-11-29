#if DEBUG
    import Foundation
    import ManyakNotification

    /// 실행 인자 `-debugSkipNotificationPermission YES`로 켜는 Debug 전용 권한 대역입니다.
    ///
    /// 권한은 시스템 값을 그대로 읽고 요청만 시스템 창 없이 거절로 끝냅니다. 답할 사람이 없는 시뮬레이터에서
    /// 메인 셸이 나타날 때마다 뜨는 권한 창이 화면 캡처를 가리지 않게 합니다. 출시 빌드에는 없습니다.
    struct DebugSilentNotificationAuthorization: NotificationAuthorizing {
        static var isLaunched: Bool { UserDefaults.standard.bool(forKey: "debugSkipNotificationPermission") }

        private let system = SystemNotificationAuthorization()

        func authorization() async -> NotificationAuthorization {
            await system.authorization()
        }

        func requestAuthorization() async -> Bool { false }
    }
#endif
