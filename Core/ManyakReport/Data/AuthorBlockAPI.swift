import ManyakCommon
import ManyakNetwork

/// `stories/{storyId}/author-block` 요청입니다. 서버가 작성자를 스토리로 찾으므로 작성자 식별자를 보내지 않습니다.
///
/// 성공하면 공개 스토리 목록이 다시 읽도록 `changes`로 알립니다.
public struct AuthorBlockAPI: AuthorBlocking {
    private let client: AuthorizedHTTPClient
    private let changes: AuthorBlockChanges

    public init(client: AuthorizedHTTPClient, changes: AuthorBlockChanges) {
        self.client = client
        self.changes = changes
    }

    /// 응답의 차단 항목은 차단 목록이 따로 읽으므로 받지 않습니다.
    public func blockAuthor(ofStory storyId: String) async throws(CancellationError) -> DomainResult<Void> {
        try await send(.post, storyId: storyId)
    }

    public func unblockAuthor(ofStory storyId: String) async throws(CancellationError) -> DomainResult<Void> {
        try await send(.delete, storyId: storyId)
    }

    private func send(
        _ method: HTTPMethod,
        storyId: String
    ) async throws(CancellationError) -> DomainResult<Void> {
        let result = try await client.send(HTTPRequest(method, "stories/\(storyId)/author-block"))
        if case .success = result { changes.notify() }
        return result
    }
}
