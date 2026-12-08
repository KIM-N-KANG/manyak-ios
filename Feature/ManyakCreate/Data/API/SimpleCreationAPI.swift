import Foundation
import ManyakCommon
import ManyakNetwork

/// 간편 제작의 카탈로그 요청입니다. 장르, 키워드와 화풍은 토큰 없이 보냅니다.
public struct SimpleCreationAPI: KeywordCatalogSource, ArtStyleCatalogSource {
    private let client: HTTPClient

    public init(client: HTTPClient) {
        self.client = client
    }

    public func keywordTags() async throws(CancellationError) -> DomainResult<[StoryTag]> {
        try await client.send(HTTPRequest(.get, "stories/simple/tags"), decoding: [TagDTO].self)
            .map { $0.compactMap(\.entity) }
    }

    public func genres(query: String) async throws(CancellationError) -> DomainResult<GenreCatalog> {
        let items = query.isEmpty ? [] : [URLQueryItem(name: "query", value: query)]
        return try await client.send(HTTPRequest(.get, "stories/genres", query: items), decoding: GenreCatalogDTO.self)
            .map(\.entity)
    }

    public func artStyles() async throws(CancellationError) -> DomainResult<[ArtStyle]> {
        try await client.send(HTTPRequest(.get, "stories/art-styles"), decoding: [ArtStyleDTO].self)
            .map { $0.map(\.entity) }
    }
}

/// 화풍 목록의 항목입니다. 설명은 화면에 쓰지 않습니다.
struct ArtStyleDTO: Decodable, Sendable {
    let code: String
    let name: String
    let previewImageUrl: String?

    var entity: ArtStyle {
        ArtStyle(code: code, name: name, previewImageURL: previewImageUrl.flatMap(URL.init(string:)))
    }
}

struct TagDTO: Decodable, Sendable {
    let id: Int64
    let name: String
    let category: String

    var entity: StoryTag? {
        StoryTagCategory(rawValue: category).map { StoryTag(id: id, name: name, category: $0) }
    }
}

struct GenreCatalogDTO: Decodable, Sendable {
    struct Item: Decodable, Sendable {
        let id: Int64
        let name: String
    }

    let genres: [Item]?
    let featuredGenres: [Item]?

    var entity: GenreCatalog {
        GenreCatalog(
            genres: (genres ?? []).map { Genre(id: $0.id, name: $0.name) },
            featured: (featuredGenres ?? []).map { Genre(id: $0.id, name: $0.name) }
        )
    }
}
