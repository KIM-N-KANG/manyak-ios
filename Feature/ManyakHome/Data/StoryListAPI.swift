import Foundation
import ManyakCommon
import ManyakNetwork

/// 홈 탭 묶음의 공개 스토리 목록 요청입니다.
///
/// 탐색은 회원 본인 스토리를 서버가 빼도록 토큰을 싣습니다.
public struct StoryListAPI: ExploreStoryPages {
    private let client: AuthorizedHTTPClient

    public init(client: AuthorizedHTTPClient) {
        self.client = client
    }

    public func explorePage(after cursor: String?) async throws(CancellationError) -> DomainResult<StoryPage> {
        let query = cursor.map { [URLQueryItem(name: "cursor", value: $0)] } ?? []
        return try await client.send(
            HTTPRequest(.get, "stories/explore", query: query),
            decoding: StoryPageDTO.self
        )
        .map(\.entity)
    }
}
