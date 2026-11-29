import Foundation
import ManyakCommon
import ManyakNetwork

/// 좋아요 등록과 취소입니다. 둘 다 같은 결과를 여러 번 보내도 204이고 갱신된 수를 주지 않습니다.
public struct StoryLikeAPI: StoryLiking {
    private let client: AuthorizedHTTPClient

    public init(client: AuthorizedHTTPClient) {
        self.client = client
    }

    public func setLiked(_ liked: Bool, storyId: String) async throws(CancellationError) -> DomainResult<Void> {
        try await client.send(HTTPRequest(liked ? .post : .delete, "stories/\(storyId)/like"))
    }
}
