import ManyakCommon
import ManyakNetwork

/// `POST stories/{storyId}/reports` 요청입니다. 성공은 본문 없는 201입니다.
///
/// 오류는 기본 변환을 따릅니다. 401과 403은 `unauthorized`, `accountSuspended`가 되지만 신고 결과만으로 세션을 끝내지 않습니다.
public struct StoryReportAPI: StoryReporting {
    private let client: AuthorizedHTTPClient

    public init(client: AuthorizedHTTPClient) {
        self.client = client
    }

    public func report(_ submission: StoryReportSubmission) async throws(CancellationError) -> DomainResult<Void> {
        try await client.send(
            HTTPRequest(
                .post,
                "stories/\(submission.storyId)/reports",
                body: StoryReportBody(reason: submission.reason.rawValue, detail: submission.detail)
            )
        )
    }
}

private struct StoryReportBody: Encodable, Sendable {
    let reason: String
    let detail: String?

    enum CodingKeys: CodingKey {
        case reason
        case detail
    }

    // 합성된 인코딩은 nil 키를 빼므로 작성하지 않은 상세를 명시적인 null로 보냅니다.
    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(reason, forKey: .reason)
        try container.encode(detail, forKey: .detail)
    }
}
