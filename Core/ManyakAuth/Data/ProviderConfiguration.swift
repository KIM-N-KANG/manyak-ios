import Foundation

/// 빌드에 들어온 제공자 키입니다. 키는 `Config/Secrets.xcconfig`에서 `Info.plist`로 들어옵니다.
///
/// 키가 비었거나 복귀 URL 스킴이 등록되지 않은 제공자는 `nil`이며 SDK를 부르지 않고 `providerNotConfigured`로 끝냅니다.
/// Google SDK는 스킴이 없으면 예외로 앱을 끝내므로 키만 보지 않고 스킴까지 확인합니다.
public struct ProviderConfiguration: Sendable, Equatable {
    public struct Google: Sendable, Equatable {
        public let clientID: String
        /// ID 토큰의 대상(aud)입니다. 서버가 이 값으로 토큰을 검증합니다.
        public let serverClientID: String
    }

    public let google: Google?
    public let kakaoAppKey: String?

    public init(infoDictionary: [String: Any]) {
        let schemes = Self.urlSchemes(in: infoDictionary)
        let clientID = Self.value("ManyakGoogleIOSClientID", in: infoDictionary)
        let serverClientID = Self.value("ManyakGoogleServerClientID", in: infoDictionary)
        if let clientID, let serverClientID, schemes.contains(Self.googleScheme(for: clientID)) {
            google = Google(clientID: clientID, serverClientID: serverClientID)
        } else {
            google = nil
        }
        let kakaoAppKey = Self.value("ManyakKakaoNativeAppKey", in: infoDictionary)
        self.kakaoAppKey = kakaoAppKey.flatMap { schemes.contains(Self.kakaoScheme(for: $0)) ? $0 : nil }
    }

    /// Google 문서의 역순 클라이언트 ID입니다. SDK와 같은 규칙으로 점 사이 조각을 뒤집습니다.
    static func googleScheme(for clientID: String) -> String {
        clientID.split(separator: ".", omittingEmptySubsequences: false).reversed().joined(separator: ".").lowercased()
    }

    static func kakaoScheme(for appKey: String) -> String {
        "kakao\(appKey)".lowercased()
    }

    private static func value(_ key: String, in infoDictionary: [String: Any]) -> String? {
        let value = (infoDictionary[key] as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
        return value.isEmpty ? nil : value
    }

    /// URL 스킴은 대소문자를 구분하지 않으므로 소문자로 비교합니다.
    private static func urlSchemes(in infoDictionary: [String: Any]) -> Set<String> {
        let types = infoDictionary["CFBundleURLTypes"] as? [[String: Any]] ?? []
        let schemes = types.flatMap { $0["CFBundleURLSchemes"] as? [String] ?? [] }
        return Set(schemes.map { $0.lowercased() })
    }
}
