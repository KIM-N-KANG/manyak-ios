import Foundation
import ManyakCommon
import ManyakNetwork

/// 홈 탭 묶음의 공개 스토리 목록 요청입니다.
///
/// 탐색은 회원이면 본인 스토리를 서버가 빼도록 토큰을 싣습니다. 검색과 장르는 본인 스토리도 결과에 넣으므로 토큰 없이 보냅니다.
public struct StoryListAPI: ExploreStoryPages, StorySearchPages, FeaturedGenreList, HomeSectionsSource,
    PopularOriginalStories
{
    private let client: HTTPClient
    private let optionalAuthClient: OptionalAuthHTTPClient

    public init(client: HTTPClient, optionalAuthClient: OptionalAuthHTTPClient) {
        self.client = client
        self.optionalAuthClient = optionalAuthClient
    }

    /// 홈은 토큰을 싣지 않습니다.
    public func homeSections() async throws(CancellationError) -> DomainResult<[HomeSection]> {
        try await client.send(HTTPRequest(.get, "stories/home"), decoding: StoryHomeDTO.self).map(\.entity)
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
        return try await client.send(HTTPRequest(.get, "stories/search", query: items), decoding: StoryPageDTO.self)
            .map(\.entity)
    }

    public func featuredGenres() async throws(CancellationError) -> DomainResult<[String]> {
        try await client.send(HTTPRequest(.get, "stories/genres"), decoding: GenreCatalogDTO.self)
            .map { ($0.featuredGenres ?? []).map(\.name).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty } }
    }
}
