import Foundation
import ManyakCommon
import ManyakNetwork

/// 내 채팅 목록 조회입니다. 서버 기본 개수(100)를 받고 다음 페이지는 없습니다.
public struct ChatListAPI: ChatListSource {
    private let client: AuthorizedHTTPClient

    public init(client: AuthorizedHTTPClient) {
        self.client = client
    }

    public func myChats() async throws(CancellationError) -> DomainResult<[ChatSummary]> {
        try await client.send(HTTPRequest(.get, "users/me/chats"), decoding: [ChatSummaryDTO].self)
            .map { $0.compactMap(\.entity) }
    }
}

/// `GET users/me/chats`의 항목입니다. 식별자 밖의 필드가 빠지거나 틀려도 카드 하나 때문에 목록이 실패하지 않게 둡니다.
struct ChatSummaryDTO: Decodable, Sendable {
    let id: String?
    let storyId: String?
    let storyTitle: String?
    let thumbnailUrlSm: String?
    let lastStoryPreview: String?
    let turnCount: Int?
    let updatedAt: String?

    /// 열 수 없는 카드라 ID가 없으면 뺍니다.
    var entity: ChatSummary? {
        guard let id = id.nonBlank else { return nil }
        return ChatSummary(
            id: id,
            storyId: storyId.nonBlank,
            storyTitle: storyTitle.nonBlank,
            thumbnailURL: thumbnailUrlSm.nonBlank.flatMap(URL.init(string:)),
            lastStoryPreview: lastStoryPreview.nonBlank,
            turnCount: max(0, turnCount ?? 0),
            updatedAt: updatedAt.flatMap(ServerJSON.date(from:))
        )
    }
}
