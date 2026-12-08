/// Crashlytics SDK 경계입니다. 앱 타깃이 SDK로 구현하고 테스트는 Fake로 바꿔 남기는 값을 확인합니다.
///
/// `Analytics`는 잠금 안에서만 부르므로 구현은 호출을 다시 직렬화하지 않아도 됩니다.
public protocol CrashlyticsClient: AnyObject, Sendable {
    /// `nil`은 사용자 연결을 해제합니다.
    func setUserId(_ userId: String?)
    func setCustomValue(_ value: String, forKey key: String)
    func log(_ message: String)
    func record(_ report: NonFatalReport)
}

/// non-fatal 하나입니다. 같은 종류와 상태 코드끼리 묶여 보입니다.
public struct NonFatalReport: Hashable, Sendable {
    /// `DomainError`의 고정 문자열입니다.
    public let errorType: String
    public let status: Int?
    /// 실패한 그 요청의 응답 값입니다. 이 보고에만 싣습니다.
    public let requestId: String?
}
