/// 분석 기준 카탈로그의 앱 이벤트 하나입니다. 이름과 프로퍼티는 분석 기준 문서의 값을 그대로 씁니다.
///
/// 이름에 값을 넣지 않습니다. `screen_name`, `is_logged_in`, `user_id`는 어댑터가 붙이므로 넣지 않습니다.
public struct AnalyticsEvent: Hashable, Sendable {
    public let name: String
    public let properties: [String: AnalyticsValue]

    /// 값이 `nil`인 프로퍼티는 보내지 않습니다.
    public init(_ name: String, _ properties: [String: AnalyticsValue?] = [:]) {
        self.name = name
        self.properties = properties.compactMapValues { $0 }
    }

    /// 이름의 두 번째 토큰입니다. 웹, Android와 같은 규칙이라 대시보드가 플랫폼을 나누지 않고 같은 필터를 씁니다.
    public var screenName: String {
        let tokens = name.split(separator: "_")
        return tokens.count > 1 ? String(tokens[1]) : name
    }
}

/// 이벤트 프로퍼티와 사용자 속성에 싣는 기본 값입니다.
public enum AnalyticsValue: Hashable, Sendable {
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
}

extension AnalyticsValue: ExpressibleByStringLiteral, ExpressibleByIntegerLiteral, ExpressibleByFloatLiteral,
    ExpressibleByBooleanLiteral
{
    public init(stringLiteral value: String) { self = .string(value) }
    public init(integerLiteral value: Int) { self = .int(value) }
    public init(floatLiteral value: Double) { self = .double(value) }
    public init(booleanLiteral value: Bool) { self = .bool(value) }
}
