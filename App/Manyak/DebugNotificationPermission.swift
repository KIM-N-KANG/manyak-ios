#if DEBUG
    import Foundation
    import ManyakNotification

    /// 실행 인자 `-debugSkipNotificationPermission YES`로 켜는 Debug 전용 권한 대역입니다.
    ///
    /// 권한은 시스템 값을 그대로 읽고, 요청은 권한을 미결정으로 둔 채 묻지 않고 끝냅니다. 답할 사람이 없는 시뮬레이터에서
    /// 실행마다 메인 셸이 처음 나타날 때 뜨는 권한 창이 화면 캡처를 가리지 않게 합니다. 거부한 상태와는 다릅니다.
    /// 출시 빌드에는 없습니다.
    struct DebugSilentNotificationAuthorization: NotificationAuthorizing {
        static var isLaunched: Bool { UserDefaults.standard.bool(forKey: "debugSkipNotificationPermission") }

        private let system = SystemNotificationAuthorization()

        func authorization() async -> NotificationAuthorization {
            await system.authorization()
        }

        func requestAuthorization() async -> Bool { false }
    }
#endif
