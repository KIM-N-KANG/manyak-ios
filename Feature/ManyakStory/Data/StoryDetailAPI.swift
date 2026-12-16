import Foundation
import ManyakCommon
import ManyakNetwork

/// 스토리 상세 요청입니다. 회원이면 소유 판정과 좋아요 여부를 받으려고 토큰을 싣습니다.
public struct StoryDetailAPI: StoryDetailSource {
    private let client: OptionalAuthHTTPClient

    public init(client: OptionalAuthHTTPClient) {
        self.client = client
    }

    public func storyDetail(id: String) async throws(CancellationError) -> DomainResult<StoryDetail> {
        try await client.send(HTTPRequest(.get, "stories/\(id)"), decoding: StoryDetailDTO.self)
            .map(\.entity)
    }
}
