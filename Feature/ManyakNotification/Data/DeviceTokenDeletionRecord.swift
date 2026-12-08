import Foundation

/// 세션 종료 정리에서 기기 FCM 토큰을 지우지 못했다는 표시입니다.
///
/// 로그아웃 정리 뒤에도 남아야 하므로 회원 suite가 아니라 기기 suite에 둡니다. 삭제나 다음 회원의 등록이
/// 성공하면 지웁니다.
public struct DeviceTokenDeletionRecord: @unchecked Sendable {
    // UserDefaults는 문서상 여러 스레드에서 써도 안전하지만 SDK가 Sendable로 표시하지 않습니다.
    private let defaults: UserDefaults

    /// 출시 뒤 바꾸면 이전 버전이 남긴 미완료 표시를 읽지 못합니다.
    static let key = "notification.device_token_delete_pending"

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    var isPending: Bool {
        defaults.bool(forKey: Self.key)
    }

    func mark() {
        defaults.set(true, forKey: Self.key)
    }

    func clear() {
        defaults.removeObject(forKey: Self.key)
    }
}
