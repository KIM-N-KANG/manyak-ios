import Foundation
import ManyakCommon
import ManyakNetwork

/// `users/me/blocks` 요청입니다. 페이지 크기는 서버 기본값을 씁니다.
///
/// 해제는 `requests`가 화면 수명과 무관하게 끝까지 보내고, 성공하면 공개 스토리 목록에 알립니다.
public struct BlockedAuthorAPI: BlockedAuthorAccess {
    private let client: AuthorizedHTTPClient
    private let requests: AuthorBlockRequests

    public init(client: AuthorizedHTTPClient, requests: AuthorBlockRequests) {
        self.client = client
        self.requests = requests
    }

    func page(after cursor: String?) async throws(CancellationError) -> DomainResult<BlockedAuthorPage> {
        // 해제를 누르고 나갔다가 바로 돌아와도 해제 중이던 항목이 목록에 다시 나오지 않게 합니다.
        if cursor == nil { await requests.waitForRunning() }
        let query = cursor.map { [URLQueryItem(name: "cursor", value: $0)] } ?? []
        return try await client.send(
            HTTPRequest(.get, "users/me/blocks", query: query),
            decoding: BlockedAuthorPageDTO.self
        )
        .map(\.entity)
    }

    /// 이미 해제한 항목도 서버가 204로 답합니다.
    func unblock(id: String) async throws(CancellationError) -> DomainResult<Void> {
        try await requests.run { [client] () async throws(CancellationError) in
            try await client.send(HTTPRequest(.delete, "users/me/blocks/\(id)"))
        }
    }
}

struct BlockedAuthorPageDTO: Decodable, Sendable {
    struct Item: Decodable, Sendable {
        let blockId: String
        let nickname: String
        let profileImageUrl: String?
        let blockedAt: String?
    }

    let items: [Item]
    let nextCursor: String?

    var entity: BlockedAuthorPage {
        BlockedAuthorPage(
            items: items.map {
                BlockedAuthor(
                    id: $0.blockId,
                    nickname: $0.nickname,
                    profileImageURL: $0.profileImageUrl.flatMap(URL.init(string:)),
                    blockedAt: $0.blockedAt.flatMap(ServerJSON.date(from:))
                )
            },
            nextCursor: nextCursor
        )
    }
}
