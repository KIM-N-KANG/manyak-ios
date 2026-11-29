import Foundation
import ManyakCommon
import ManyakNetwork

extension ChatStreamRequest {
    func httpRequest(chatId: String) -> HTTPRequest {
        switch self {
        case .continue(let userInput, let source, let lastTurnId, let realtimeImage):
            HTTPRequest(
                .post,
                "chats/\(chatId)/turns/stream",
                body: ContinueBody(
                    userInput: userInput,
                    source: source,
                    lastTurnId: lastTurnId,
                    realtimeImage: realtimeImage
                )
            )
        case .regenerate(let turnId, let realtimeImage):
            HTTPRequest(
                .post,
                "chats/\(chatId)/turns/regenerate/stream",
                body: RegenerateBody(turnId: turnId, realtimeImage: realtimeImage)
            )
        case .edit(let turnId, let userInput, let realtimeImage):
            HTTPRequest(
                .post,
                "chats/\(chatId)/turns/edit/stream",
                body: EditBody(
                    turnId: turnId,
                    userInput: userInput.trimmingCharacters(in: .whitespacesAndNewlines),
                    userSource: "typed",
                    realtimeImage: realtimeImage
                )
            )
        case .reconnect(let generationId):
            HTTPRequest(.get, "chats/\(chatId)/generations/\(generationId)/stream")
        }
    }
}

/// 이어쓰기 본문입니다. 서버는 `lastTurnId`가 빠지면 마지막 턴 비교를 건너뛰므로 첫 턴도 `null`을 명시합니다.
/// `realtimeImage`도 서버 기본값(켬)에 기대지 않고 늘 보냅니다.
/// 추천에서 온 입력은 원본 턴과 순번을 함께 싣고, 원본 턴이 없으면 순번도 싣지 않습니다.
struct ContinueBody: Encodable, Sendable {
    let userInput: String
    let source: ChatInputSource
    let lastTurnId: Int64?
    let realtimeImage: Bool

    private enum CodingKeys: String, CodingKey {
        case userInput, userSource, sourceTurnId, choiceOrder, lastTurnId, realtimeImage
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(userInput, forKey: .userInput)
        switch source {
        case .typed:
            try container.encode("typed", forKey: .userSource)
        case .choice(let turnId, let order), .editedChoice(let turnId, let order):
            let isChoice = if case .choice = source { true } else { false }
            try container.encode(isChoice ? "choice" : "edited_choice", forKey: .userSource)
            if let turnId {
                try container.encode(turnId, forKey: .sourceTurnId)
                try container.encode(order, forKey: .choiceOrder)
            }
        }
        try container.encode(lastTurnId, forKey: .lastTurnId)
        try container.encode(realtimeImage, forKey: .realtimeImage)
    }
}

struct RegenerateBody: Encodable, Sendable {
    let turnId: Int64
    let realtimeImage: Bool
}

struct EditBody: Encodable, Sendable {
    let turnId: Int64
    let userInput: String
    let userSource: String
    let realtimeImage: Bool
}

/// SSE 이벤트 하나를 해석한 결과입니다.
enum DecodedChatStreamEvent: Equatable {
    case event(ChatStreamEvent)
    case completed
    case failed
    /// 모르는 이벤트이거나 데이터를 해석하지 못했습니다. 그 이벤트만 버리고 계속 읽습니다.
    case ignored

    init(_ event: ServerSentEvent) {
        switch event.name {
        case "started":
            let id = Self.object(event.data)?["generationId"] as? String
            self = .event(.started(generationId: id.flatMap { $0.isEmpty ? nil : $0 }))
        case "token":
            self = Self.token(event.data).map { .event(.token($0)) } ?? .ignored
        case "character_image":
            let object = Self.object(event.data)
            guard let name = object?["name"] as? String, !name.isEmpty,
                let url = object?["imageUrl"] as? String, !url.isEmpty
            else {
                self = .ignored
                return
            }
            self = .event(.characterImage(name: name, url: url))
        case "completed":
            self = .completed
        case "error":
            self = .failed
        default:
            self = .ignored
        }
    }

    /// JSON 객체면 `text` 문자열, JSON이 아니면 데이터 원문입니다. `text`가 없는 객체와 그 밖의 JSON 값은 버립니다.
    private static func token(_ data: String) -> String? {
        guard let parsed = try? JSONSerialization.jsonObject(with: Data(data.utf8), options: .fragmentsAllowed) else {
            return data
        }
        return (parsed as? [String: Any])?["text"] as? String
    }

    private static func object(_ data: String) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: Data(data.utf8))) as? [String: Any]
    }
}

extension DomainError {
    /// 스트림을 열지 못한 응답의 상태입니다. 인증 경계가 바꾼 401과 403도 상태로 돌려 채팅방이 상태로만 나누게 합니다.
    var streamStatus: Int? {
        switch self {
        case .unauthorized: 401
        case .accountSuspended: 403
        case .server(let status, _, _): status
        default: nil
        }
    }
}
