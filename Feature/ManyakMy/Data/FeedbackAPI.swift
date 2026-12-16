import ManyakCommon
import ManyakNetwork

/// 피드백 제출 요청입니다. 플랫폼 `IOS`와 마케팅 버전을 함께 보냅니다. 게스트도 보낼 수 있습니다.
public struct FeedbackAPI: FeedbackSending {
    private let client: OptionalAuthHTTPClient
    private let appVersion: String?

    /// - Parameter appVersion: `CFBundleShortVersionString`입니다.
    public init(client: OptionalAuthHTTPClient, appVersion: String?) {
        self.client = client
        self.appVersion = appVersion
    }

    func send(body: String, email: String?) async throws(CancellationError) -> DomainResult<Void> {
        try await client.send(
            HTTPRequest(
                .post,
                "feedbacks",
                body: FeedbackBody(body: body, email: email, platform: "IOS", appVersion: appVersion)
            )
        )
    }
}

/// `POST feedbacks`의 본문입니다. 이메일이 없으면 키를 빼고 보냅니다.
struct FeedbackBody: Encodable, Sendable {
    let body: String
    let email: String?
    let platform: String
    let appVersion: String?
}
