import Foundation
import ManyakCommon
import ManyakNetwork

/// 새 채팅 생성 요청(`POST chats`)입니다. 고르지 않은 시작 상황과 페르소나는 키 자체를 보내지 않습니다.
public struct ChatStartAPI: ChatStarter {
    private let client: AuthorizedHTTPClient
    private let listChanges: ChatListChanges

    public init(client: AuthorizedHTTPClient, listChanges: ChatListChanges) {
        self.client = client
        self.listChanges = listChanges
    }

    public func startChat(
        storyId: String,
        startSettingId: String?,
        personaId: String?
    ) async throws(CancellationError) -> DomainResult<String> {
        let body = ChatStartBody(storyId: storyId, startSettingId: startSettingId, personaId: personaId)
        let result = try await client.send(HTTPRequest(.post, "chats", body: body), decoding: CreatedChatDTO.self)
            .map(\.id)
        if case .success = result { listChanges.notify() }
        return result
    }
}

struct ChatStartBody: Encodable, Sendable {
    let storyId: String
    let startSettingId: String?
    let personaId: String?
}

/// 응답 가운데 만든 채팅의 ID만 읽습니다. 프롤로그와 추천 입력은 채팅방이 다시 읽습니다.
struct CreatedChatDTO: Decodable, Sendable {
    let id: String
}
