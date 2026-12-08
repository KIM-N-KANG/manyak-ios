import Foundation
import ManyakCommon
import ManyakNetwork

/// 소유한 스토리를 지우는 요청입니다. 서버는 소유자가 아니면 403, 없으면 404를 줍니다.
public struct StoryDeletionAPI: StoryDeletion {
    private let client: AuthorizedHTTPClient

    public init(client: AuthorizedHTTPClient) {
        self.client = client
    }

    public func deleteStory(id: String) async throws(CancellationError) -> DomainResult<Void> {
        let result = try await client.send(HTTPRequest(.delete, "stories/\(id)"))
        // 이미 지워진 스토리는 지우려던 결과와 같습니다.
        if case .failure(.server(404, _, _)) = result { return .success(()) }
        return result
    }
}
