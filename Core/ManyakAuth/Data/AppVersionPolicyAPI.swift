import Foundation
import ManyakCommon
import ManyakNetwork

/// `GET app-version-policies/ios`입니다. 토큰 없이 보냅니다.
public struct AppVersionPolicyAPI: AppVersionPolicySource {
    private let client: HTTPClient

    public init(client: HTTPClient) {
        self.client = client
    }

    public func policy() async throws(CancellationError) -> DomainResult<AppVersionPolicy> {
        try await client.send(HTTPRequest(.get, "app-version-policies/ios"), decoding: Body.self).map(\.policy)
    }

    private struct Body: Decodable, Sendable {
        let minimumVersion: String?
        let recommendedVersion: String?
        let storeUrl: String?

        /// 버전 형식이 아닌 값은 그 단계가 없는 것으로 봅니다. https가 아니거나 호스트가 없는 링크는 열지 않습니다.
        var policy: AppVersionPolicy {
            AppVersionPolicy(
                minimumVersion: minimumVersion.flatMap(AppVersion.init),
                recommendedVersion: recommendedVersion.flatMap(AppVersion.init),
                storeURL: storeUrl.flatMap(URL.init(string:)).flatMap { url in
                    url.scheme?.lowercased() == "https" && !(url.host() ?? "").isEmpty ? url : nil
                }
            )
        }
    }
}
