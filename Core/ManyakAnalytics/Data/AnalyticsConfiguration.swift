import Foundation

/// 빌드 구성별 분석 설정입니다. 키는 `Config/Secrets.xcconfig`에서 `Info.plist`로 들어옵니다.
public struct AnalyticsConfiguration: Sendable {
    /// 비어 있으면 Amplitude SDK를 만들지 않습니다.
    public let amplitudeAPIKey: String
    /// Debug는 이벤트를 콘솔에 남기고 크래시 리포트를 수집하지 않습니다.
    public let isDebugBuild: Bool

    /// Amplitude에 보내지 않는 기기 문맥 항목입니다. 모든 빌드 구성에 같게 적용합니다.
    ///
    /// IP를 빼면 Amplitude 서버가 요청 IP로 위치를 추정하지 않습니다. IP를 빼면 SDK가 대신 기기 지역 설정을
    /// 국가로 싣기 때문에 국가도 뺍니다. 지역, 도시, DMA는 지금 SDK가 직접 싣지 않지만 함께 끕니다.
    public static let amplitudeUntrackedContext: Set<AmplitudeContextField> = [
        .ipAddress, .country, .region, .city, .dma,
    ]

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

/// Amplitude SDK가 이벤트마다 자동으로 싣는 기기 문맥 항목입니다. 앱 타깃이 SDK의 추적 설정으로 옮깁니다.
public enum AmplitudeContextField: Sendable, CaseIterable {
    case versionName
    case osName
    case osVersion
    case deviceManufacturer
    case deviceModel
    case carrier
    case ipAddress
    case country
    case region
    case city
    case dma
    case idfv
    case language
    case platform
}
