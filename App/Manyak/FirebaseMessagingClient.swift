import FirebaseMessaging
import Foundation
import ManyakNotification

/// Firebase Messaging으로 APNs 기기 토큰을 넘기고 FCM 등록 토큰을 받습니다.
///
/// Info.plist에서 앱 위임 가로채기를 껐으므로 기기 토큰은 앱 위임 객체가 받아 여기로 넘깁니다.
/// Messaging은 SDK 안에서 호출을 직렬화하는 공유 인스턴스이고 이 객체의 상태는 잠금 안에서만 바꿉니다.
final class FirebaseMessagingClient: NSObject, PushTokenProviding, MessagingDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private var continuations: [UUID: AsyncStream<String>.Continuation] = [:]
    /// 구독 전에 온 토큰도 새 구독자가 받도록 마지막 값을 둡니다. APNs 기기 토큰을 넘기면 SDK가 바로 알립니다.
    private var latestToken: String?

    /// Firebase를 초기화한 증거 값이 있어야 만듭니다. 초기화 전에 Messaging을 부르면 SDK가 멈춥니다.
    init(_ firebase: ManyakFirebase) {
        super.init()
        Messaging.messaging().delegate = self
    }

    func setAPNsToken(_ token: Data) async {
        Messaging.messaging().apnsToken = token
    }

    func currentToken() async -> String? {
        // APNs 기기 토큰이 오기 전에는 SDK가 오류로 답합니다. 토큰이 오면 갱신 알림으로 다시 받습니다.
        try? await Messaging.messaging().token()
    }

    func tokenUpdates() -> AsyncStream<String> {
        let id = UUID()
        let (stream, continuation) = AsyncStream.makeStream(of: String.self, bufferingPolicy: .bufferingNewest(1))
        let latest = lock.withLock {
            continuations[id] = continuation
            return latestToken
        }
        if let latest { continuation.yield(latest) }
        continuation.onTermination = { [weak self] _ in
            self?.lock.withLock { _ = self?.continuations.removeValue(forKey: id) }
        }
        return stream
    }

    func deleteToken() async -> Bool {
        do {
            try await Messaging.messaging().deleteToken()
            return true
        } catch {
            return false
        }
    }

    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let fcmToken else { return }
        let targets = lock.withLock {
            latestToken = fcmToken
            return Array(continuations.values)
        }
        for continuation in targets {
            continuation.yield(fcmToken)
        }
    }
}
