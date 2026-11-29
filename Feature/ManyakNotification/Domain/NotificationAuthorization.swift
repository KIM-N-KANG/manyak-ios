/// 기기의 알림 표시 권한입니다. 서버의 수신 동의와 다른 값이라 함께 저장하지 않습니다.
public enum NotificationAuthorization: Equatable, Sendable {
    /// 시스템이 아직 묻지 않았습니다. 이때만 앱이 요청 창을 띄울 수 있습니다.
    case notDetermined
    case denied
    /// 알림 표시가 허용입니다. 조용히 전달하는 임시 허용도 여기에 듭니다.
    case authorized
}

/// 알림 권한을 읽고 요청하는 포트입니다. 구현은 시스템 알림 센터이고 테스트는 대역을 씁니다.
public protocol NotificationAuthorizing: Sendable {
    func authorization() async -> NotificationAuthorization
    /// 알림 표시와 소리를 요청합니다. 배지와 임시 허용은 요청하지 않습니다. 허용되면 `true`입니다.
    func requestAuthorization() async -> Bool
}
