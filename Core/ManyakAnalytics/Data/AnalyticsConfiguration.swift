import Foundation

/// 빌드 구성별 분석 설정입니다. 키는 `Config/Secrets.xcconfig`에서 `Info.plist`로 들어옵니다.
public struct AnalyticsConfiguration: Sendable {
    /// 비어 있으면 Amplitude SDK를 만들지 않습니다.
    public let amplitudeAPIKey: String
    /// Debug는 이벤트를 콘솔에 남기고 크래시 리포트를 수집하지 않습니다.
    public let isDebugBuild: Bool

    public init(amplitudeAPIKey: String, isDebugBuild: Bool) {
        self.amplitudeAPIKey = amplitudeAPIKey.trimmingCharacters(in: .whitespaces)
        self.isDebugBuild = isDebugBuild
    }

    public init(infoDictionary: [String: Any], isDebugBuild: Bool) {
        self.init(
            amplitudeAPIKey: infoDictionary["ManyakAmplitudeAPIKey"] as? String ?? "",
            isDebugBuild: isDebugBuild
        )
    }
}
