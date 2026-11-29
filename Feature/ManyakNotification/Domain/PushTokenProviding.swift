import Foundation

/// APNs 기기 토큰을 받아 FCM 등록 토큰을 내주는 포트입니다. 구현은 앱 타깃의 Firebase Messaging이고
/// `GoogleService-Info.plist`가 없어 Firebase를 초기화하지 못한 빌드는 아무것도 하지 않는 구현을 씁니다.
public protocol PushTokenProviding: Sendable {
    /// 앱 타깃이 시스템에서 받은 APNs 기기 토큰을 넘깁니다. 실행마다 한 번 옵니다.
    func setAPNsToken(_ token: Data) async
    /// 지금의 FCM 등록 토큰입니다. APNs 기기 토큰이 오기 전이거나 받지 못하면 `nil`입니다.
    func currentToken() async -> String?
    /// 토큰이 생기거나 바뀔 때마다 새 값을 냅니다. 구독하기 전에 받은 토큰이 있으면 그 마지막 값을 먼저 냅니다.
    func tokenUpdates() -> AsyncStream<String>
    /// 기기의 FCM 등록 토큰을 지웁니다. 성공하면 `true`입니다.
    func deleteToken() async -> Bool
}

/// Firebase를 초기화하지 못한 빌드의 구현입니다. 토큰이 없어 등록과 삭제 요청을 보내지 않습니다.
public struct UnavailablePushTokens: PushTokenProviding {
    public init() {}

    public func setAPNsToken(_ token: Data) async {}

    public func currentToken() async -> String? {
        nil
    }

    public func tokenUpdates() -> AsyncStream<String> {
        AsyncStream { $0.finish() }
    }

    public func deleteToken() async -> Bool {
        true
    }
}
