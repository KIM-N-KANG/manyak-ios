import Foundation
import ManyakCommon
import ManyakNetwork

/// 채팅방이 보내는 일반 요청입니다. 스트림 요청은 따로 둡니다.
public struct ChatRoomAPI: ChatDetailSource, ChatChoicesGenerating, ChatModelSource, ChatMenuActions {
    private let client: AuthorizedHTTPClient

    public init(client: AuthorizedHTTPClient) {
        self.client = client
    }

    public func chatDetail(id: String) async throws(CancellationError) -> DomainResult<ChatDetail> {
        try await client.send(HTTPRequest(.get, "chats/\(id)"), decoding: ChatDetailDTO.self).map(\.entity)
    }

    /// 코드나 이름이 빈 모델은 고를 수 없어 뺍니다.
    public func chatModels() async throws(CancellationError) -> DomainResult<[ChatModel]> {
        try await client.send(HTTPRequest(.get, "chats/models"), decoding: [ChatModelDTO].self)
            .map { $0.compactMap(\.entity) }
    }

    /// 응답 본문의 추천은 그리지 않지만 본문이 없으면 실패로 봅니다.
    public func generateChoices(chatId: String, turnId: Int64) async throws(CancellationError) -> DomainResult<Void> {
        try await client.send(HTTPRequest(.post, "chats/\(chatId)/turns/\(turnId)/choices"), decoding: ChoicesDTO.self)
            .map { _ in () }
    }

    public func deleteChat(id: String) async throws(CancellationError) -> DomainResult<Void> {
        let result = try await client.send(HTTPRequest(.delete, "chats/\(id)"))
        if case .failure(.server(404, _, _)) = result { return .success(()) }
        return result
    }

    public func createShare(chatId: String) async throws(CancellationError) -> DomainResult<String> {
        try await client.send(HTTPRequest(.post, "chats/\(chatId)/shares"), decoding: ChatShareDTO.self).map(\.shareId)
    }
}

struct ChatShareDTO: Decodable, Sendable {
    let shareId: String
}

struct ChoicesDTO: Decodable, Sendable {
    let choices: [String]?
}
