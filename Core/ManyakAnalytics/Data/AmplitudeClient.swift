/// Amplitude SDK 경계입니다. 앱 타깃이 SDK로 구현하고 테스트는 Fake로 바꿔 호출 순서를 확인합니다.
///
/// `Analytics`는 잠금 안에서만 부르므로 구현은 호출을 다시 직렬화하지 않아도 됩니다.
public protocol AmplitudeClient: AnyObject, Sendable {
    func setDeviceId(_ deviceId: String)
    func setUserId(_ userId: String?)
    func track(_ name: String, properties: [String: AnalyticsValue])
    func setOnce(_ properties: [String: String])
    /// 세션이 없으면 음수입니다.
    func sessionId() -> Int64
}
