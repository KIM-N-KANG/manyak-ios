import Foundation

/// 빌드 구성마다 다른 요청 계층의 값입니다. 앱 타깃이 `Info.plist`에서 읽어 넘깁니다.
public struct HTTPConfiguration: Sendable {
    /// 빌드 설정 `MANYAK_BASE_URL`. 끝이 `/api/v1/`입니다.
    public let baseURL: URL
    /// 마케팅 버전(`CFBundleShortVersionString`). 모든 요청의 `X-Manyak-App-Version`에 싣습니다.
    public let appVersion: String

    public init(baseURL: URL, appVersion: String) {
        self.baseURL = baseURL
        self.appVersion = appVersion
    }

    /// `Info.plist`의 `ManyakBaseURL`과 `CFBundleShortVersionString`을 읽습니다. 둘 중 하나라도 비면 `nil`입니다.
    public init?(infoDictionary: [String: Any]) {
        guard
            let base = infoDictionary["ManyakBaseURL"] as? String,
            let baseURL = URL(string: base),
            baseURL.scheme != nil,
            let appVersion = infoDictionary["CFBundleShortVersionString"] as? String,
            !appVersion.isEmpty
        else { return nil }
        self.init(baseURL: baseURL, appVersion: appVersion)
    }

    /// 앱이 쓰는 세션 구성입니다. 응답 캐시와 쿠키를 디스크에 남기지 않아 로그아웃 정리에서 지울 HTTP 캐시가 없습니다.
    public static func makeSessionConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        return configuration
    }
}
