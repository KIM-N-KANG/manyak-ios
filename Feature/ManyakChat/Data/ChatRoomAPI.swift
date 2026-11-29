import Foundation
import ManyakCommon
import ManyakNetwork

/// 채팅방이 보내는 일반 요청입니다. 스트림 요청은 따로 둡니다.
public struct ChatRoomAPI: ChatDetailSource, ChatChoicesGenerating {
    private let client: AuthorizedHTTPClient

    public init(client: AuthorizedHTTPClient) {
        self.client = client
    }

    public func chatDetail(id: String) async throws(CancellationError) -> DomainResult<ChatDetail> {
        try await client.send(HTTPRequest(.get, "chats/\(id)"), decoding: ChatDetailDTO.self).map(\.entity)
    }

    /// 응답 본문의 추천은 그리지 않지만 본문이 없으면 실패로 봅니다.
    public func generateChoices(chatId: String, turnId: Int64) async throws(CancellationError) -> DomainResult<Void> {
        try await client.send(HTTPRequest(.post, "chats/\(chatId)/turns/\(turnId)/choices"), decoding: ChoicesDTO.self)
            .map { _ in () }
    }
}

struct ChoicesDTO: Decodable, Sendable {
    let choices: [String]?
}
