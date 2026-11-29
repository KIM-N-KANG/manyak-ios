import ManyakCommon

/// Store가 분석 이벤트를 보내는 계약입니다. reducer와 화면 `body`에서는 부르지 않습니다.
public protocol AnalyticsTracking: Sendable {
    func track(_ event: AnalyticsEvent)
}

/// 크래시 리포트의 진단 맥락과 non-fatal 보고입니다.
///
/// 화면 이름과 P0 행동 기록은 `AnalyticsTracking`이 이벤트마다 남기므로 여기서 따로 남기지 않습니다.
public protocol CrashReporting: Sendable {
    /// 이후 리포트에 붙는 지속 키입니다. `nil`은 그 키를 빈 값으로 지웁니다.
    func setCrashKeys(_ keys: CrashKeys)

    /// 호출자는 그 요청에서 예상하지 못한 실패만 넘깁니다. 오프라인처럼 화면이 안내하고 복구하는 실패는 넘기지 않습니다.
    /// 어댑터는 그중 네트워크, 응답 해석과 5xx만 보고하고 4xx, 인증, 제공자와 분류하지 못한 실패는 버립니다.
    /// 서버 오류의 `requestId`는 이 보고에만 싣고 지속 키로 두지 않습니다.
    func recordNonFatal(_ error: DomainError)
}

/// 크래시 리포트의 지속 키입니다. 공개 식별자만 싣고 사용자 입력, 토큰과 URL 원문은 넣지 않습니다.
public struct CrashKeys: Hashable, Sendable {
    public var feature: String?
    public var storyId: String?
    public var chatId: String?

    public init(feature: String?, storyId: String? = nil, chatId: String? = nil) {
        self.feature = feature
        self.storyId = storyId
        self.chatId = chatId
    }
}
