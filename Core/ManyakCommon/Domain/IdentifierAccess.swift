/// 요청과 분석 이벤트에 싣는 기기 ID입니다.
public protocol DeviceIdAccess: Sendable {
    /// 저장된 기기 ID를 돌려주고 없으면 만들어 저장합니다. 읽거나 저장하지 못하면 `nil`이며
    /// 호출자는 빈 값을 싣지 않고 요청이나 이벤트를 보내지 않습니다.
    func deviceId() async -> String?
}

/// 분석 SDK의 현재 세션 ID입니다. 앱 타깃이 분석 어댑터에 연결합니다.
public protocol SessionIdAccess: Sendable {
    /// 세션이 없으면 `nil`입니다.
    func currentSessionId() -> Int64?
}
