import Foundation
import ManyakCommon
import ManyakNetwork

/// 채팅방이 보내는 일반 요청입니다. 스트림 요청은 따로 둡니다.
public struct ChatRoomAPI: ChatDetailSource {
    private let client: AuthorizedHTTPClient

    public init(client: AuthorizedHTTPClient) {
        self.client = client
    }

    public func chatDetail(id: String) async throws(CancellationError) -> DomainResult<ChatDetail> {
        try await client.send(HTTPRequest(.get, "chats/\(id)"), decoding: ChatDetailDTO.self).map(\.entity)
    }
}
