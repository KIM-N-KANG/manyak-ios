import Foundation
import ManyakCommon
import ManyakNetwork

/// 홈 탭 묶음의 공개 스토리 목록 요청입니다.
///
/// 홈, 탐색과 검색은 회원이면 토큰을 싣습니다. 서버는 토큰이 있는 요청에서만 그 회원이 차단한 작성자의 스토리를 빼고,
/// 탐색에서는 본인 스토리도 뺍니다. 장르와 온보딩의 오리지널 목록은 회원마다 다르지 않아 토큰 없이 보냅니다.
public struct StoryListAPI: ExploreStoryPages, StorySearchPages, FeaturedGenreList, HomeSectionsSource,
    PopularOriginalStories
{
    private let client: HTTPClient
    private let optionalAuthClient: OptionalAuthHTTPClient

    public init(client: HTTPClient, optionalAuthClient: OptionalAuthHTTPClient) {
        self.client = client
        self.optionalAuthClient = optionalAuthClient
    }

    public func homeSections() async throws(CancellationError) -> DomainResult<[HomeSection]> {
        try await optionalAuthClient.send(HTTPRequest(.get, "stories/home"), decoding: StoryHomeDTO.self).map(\.entity)
    }

    /// 첫 페이지만 읽습니다. 온보딩은 다음 페이지를 이어 읽지 않습니다.
    public func popularOriginals() async throws(CancellationError) -> DomainResult<[StorySummary]> {
        let query = [URLQueryItem(name: "filter", value: "original"), URLQueryItem(name: "sort", value: "chats")]
        return try await client.send(HTTPRequest(.get, "stories", query: query), decoding: StoryPageDTO.self)
            .map(\.entity.items)
    }

    public func explorePage(after cursor: String?) async throws(CancellationError) -> DomainResult<StoryPage> {
        let query = cursor.map { [URLQueryItem(name: "cursor", value: $0)] } ?? []
        return try await optionalAuthClient.send(
            HTTPRequest(.get, "stories/explore", query: query),
            decoding: StoryPageDTO.self
        )
        .map(\.entity)
    }

    public func searchPage(
        query: String,
        after cursor: String?
    ) async throws(CancellationError) -> DomainResult<StoryPage> {
        var items = [URLQueryItem(name: "q", value: query)]
        if let cursor { items.append(URLQueryItem(name: "cursor", value: cursor)) }
        return try await optionalAuthClient.send(
            HTTPRequest(.get, "stories/search", query: items),
            decoding: StoryPageDTO.self
        )
        .map(\.entity)
    }

    public func featuredGenres() async throws(CancellationError) -> DomainResult<[String]> {
        try await client.send(HTTPRequest(.get, "stories/genres"), decoding: GenreCatalogDTO.self)
            .map { ($0.featuredGenres ?? []).map(\.name).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }
    }
}
