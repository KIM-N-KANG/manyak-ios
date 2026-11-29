import Foundation
import ManyakCommon
import ManyakNetwork

/// `GET notices`와 `GET notices/{noticeId}`입니다. 공개 조회라 인증 없는 요청 계층으로 보냅니다.
/// 페이지 크기는 서버 기본값(20건)을 씁니다. 미게시와 삭제 공지의 상세는 404입니다.
public struct NoticeAPI: NoticeReading {
    private let client: HTTPClient

    public init(client: HTTPClient) {
        self.client = client
    }

    func page(after cursor: String?) async throws(CancellationError) -> DomainResult<NoticePage> {
        let query = cursor.map { [URLQueryItem(name: "cursor", value: $0)] } ?? []
        return try await client.send(HTTPRequest(.get, "notices", query: query), decoding: NoticePageDTO.self)
            .map(\.entity)
    }

    func detail(id: String) async throws(CancellationError) -> DomainResult<NoticeDetail> {
        // 요청 계층이 경로를 인코딩합니다. 빗금과 점 경로는 진입 해석이 이미 막습니다.
        try await client.send(HTTPRequest(.get, "notices/\(id)"), decoding: NoticeDetailDTO.self)
            .map(\.entity)
    }
}

struct NoticePageDTO: Decodable, Sendable {
    struct Item: Decodable, Sendable {
        let noticeId: String
        let title: String
        let tag: String?
        let publishedAt: String?
    }

    let items: [Item]
    let nextCursor: String?

    var entity: NoticePage {
        NoticePage(
            items: items.map {
                NoticeSummary(
                    id: $0.noticeId,
                    title: $0.title,
                    tag: $0.tag.flatMap(NoticeTag.init(rawValue:)),
                    publishedAt: $0.publishedAt.flatMap(ServerJSON.date(from:))
                )
            },
            nextCursor: nextCursor
        )
    }
}

struct NoticeDetailDTO: Decodable, Sendable {
    let noticeId: String
    let title: String
    let tag: String?
    let body: String?
    let publishedAt: String?
    let updatedAt: String?

    var entity: NoticeDetail {
        NoticeDetail(
            id: noticeId,
            title: title,
            tag: tag.flatMap(NoticeTag.init(rawValue:)),
            body: body ?? "",
            publishedAt: publishedAt.flatMap(ServerJSON.date(from:)),
            updatedAt: updatedAt.flatMap(ServerJSON.date(from:))
        )
    }
}
