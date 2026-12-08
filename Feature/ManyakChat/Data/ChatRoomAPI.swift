import Foundation
import ManyakCommon
import ManyakNetwork

/// 채팅방이 보내는 일반 요청입니다. 스트림 요청은 따로 둡니다.
public struct ChatRoomAPI: ChatDetailSource, ChatChoicesGenerating, ChatModelSource, ChatMenuActions {
    private let client: AuthorizedHTTPClient
    private let listChanges: ChatListChanges

    public init(client: AuthorizedHTTPClient, listChanges: ChatListChanges) {
        self.client = client
        self.listChanges = listChanges
    }

    public func chatDetail(id: String) async throws(CancellationError) -> DomainResult<ChatDetail> {
        try await client.send(HTTPRequest(.get, "chats/\(id)"), decoding: ChatDetailDTO.self).map(\.entity)
    }

    /// 코드나 이름이 빈 모델은 고를 수 없어 뺍니다.
    public func chatModels() async throws(CancellationError) -> DomainResult<[ChatModel]> {
        try await client.send(HTTPRequest(.get, "chats/models"), decoding: [ChatModelDTO].self)
            .map { $0.compactMap(\.entity) }
    }

    /// 응답 본문의 유효 모델은 쓰지 않습니다. 화면은 사용자가 고른 값을 기준으로 둡니다.
    public func changeSettings(
        chatId: String,
        _ change: ChatSettingsChange
    ) async throws(CancellationError)
        -> DomainResult<Void>
    {
        let body: ChatSettingsRequestDTO =
            switch change {
            case .model(let code): ChatSettingsRequestDTO(model: code, longResponse: nil)
            case .longResponse(let enabled): ChatSettingsRequestDTO(model: nil, longResponse: enabled)
            }
        return try await client.send(HTTPRequest(.patch, "chats/\(chatId)", body: body))
    }

    /// 응답 본문의 추천은 그리지 않지만 본문이 없으면 실패로 봅니다.
    public func generateChoices(chatId: String, turnId: Int64) async throws(CancellationError) -> DomainResult<Void> {
        try await client.send(HTTPRequest(.post, "chats/\(chatId)/turns/\(turnId)/choices"), decoding: ChoicesDTO.self)
            .map { _ in () }
    }

    public func deleteChat(id: String) async throws(CancellationError) -> DomainResult<Void> {
        var result = try await client.send(HTTPRequest(.delete, "chats/\(id)"))
        // 이미 지워진 방도 목록에서 빠져야 하므로 성공으로 봅니다.
        if case .failure(.server(404, _, _)) = result { result = .success(()) }
        if case .success = result { listChanges.notify() }
        return result
    }

    public func createShare(chatId: String) async throws(CancellationError) -> DomainResult<String> {
        try await client.send(HTTPRequest(.post, "chats/\(chatId)/shares"), decoding: ChatShareDTO.self).map(\.shareId)
    }

    public func forkChat(chatId: String, turnId: Int64) async throws(CancellationError) -> DomainResult<String> {
        let request = HTTPRequest(.post, "chats/\(chatId)/fork", body: ChatForkRequestDTO(turnId: turnId))
        let result = try await client.send(request, decoding: CreatedChatDTO.self).map(\.id)
        if case .success = result { listChanges.notify() }
        return result
    }
}

struct ChatForkRequestDTO: Encodable, Sendable {
    let turnId: Int64
}

/// 바꾼 필드만 싣습니다. 서버는 `null`을 거절하는데 합성된 인코딩이 `nil` 필드를 키째 뺍니다.
struct ChatSettingsRequestDTO: Encodable, Sendable {
    let model: String?
    let longResponse: Bool?
}

struct ChatShareDTO: Decodable, Sendable {
    let shareId: String
}

struct ChoicesDTO: Decodable, Sendable {
    let choices: [String]?
}
