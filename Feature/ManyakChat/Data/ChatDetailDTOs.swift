import Foundation

/// `GET chats/{chatId}` 응답입니다. 식별자 밖의 필드가 빠져도 방 전체가 실패하지 않게 기본값을 둡니다.
struct ChatDetailDTO: Decodable, Sendable {
    struct Turn: Decodable, Sendable {
        let id: Int64
        let userInput: String?
        let aiOutput: String?
        let choices: [String]?
        let reachedEnding: String?
    }

    struct Generating: Decodable, Sendable {
        let type: String?
        let userInput: String?
        let targetTurnId: Int64?
        let generationId: String?
    }

    let id: String
    let storyId: String?
    let storyTitle: String?
    let prologue: String?
    let turns: [Turn]?
    let suggestedInputs: [String]?
    let generatingTurn: Generating?
    let model: String?
    let longResponse: Bool?

    var entity: ChatDetail {
        ChatDetail(
            id: id,
            storyId: storyId.nonBlank,
            storyTitle: storyTitle.nonBlank,
            prologue: prologue ?? "",
            turns: (turns ?? []).map { turn in
                ChatTurn(
                    id: turn.id,
                    userInput: turn.userInput ?? "",
                    aiOutput: turn.aiOutput ?? "",
                    choices: (turn.choices ?? []).compactMap(\.nonBlank),
                    reachedEnding: turn.reachedEnding.nonBlank
                )
            },
            suggestedInputs: (suggestedInputs ?? []).compactMap(\.nonBlank),
            generatingTurn: generatingTurn?.entity,
            model: model.nonBlank,
            longResponse: longResponse ?? false
        )
    }
}

extension ChatDetailDTO.Generating {
    /// 모르는 종류는 어디에 진행 블록을 둘지 알 수 없어 생성이 없는 것으로 봅니다. 다음 확인에서 다시 판정합니다.
    var entity: GeneratingTurn? {
        let kind: GeneratingTurn.Kind
        switch type {
        case "CONTINUE": kind = .continue
        case "REGENERATE": kind = .regenerate
        case "EDIT": kind = .edit
        default: return nil
        }
        return GeneratingTurn(
            kind: kind,
            userInput: userInput.flatMap { $0.isBlank ? nil : $0 },
            targetTurnId: targetTurnId,
            generationId: generationId.nonBlank
        )
    }
}

extension String {
    /// 앞뒤 공백을 지운 값입니다. 비면 없습니다.
    fileprivate var nonBlank: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

extension Optional where Wrapped == String {
    fileprivate var nonBlank: String? {
        self?.nonBlank
    }
}

/// `GET chats/models`의 모델 하나입니다. 할인은 회원에게 진행 중일 때만 옵니다.
struct ChatModelDTO: Decodable, Sendable {
    struct Promotion: Decodable, Sendable {
        let turnCost: Int?
    }

    let code: String?
    let name: String?
    let turnCost: Int?
    let promotion: Promotion?

    var entity: ChatModel? {
        guard let code = code.nonBlank, let name = name.nonBlank else { return nil }
        return ChatModel(code: code, name: name, turnCost: turnCost, promotionTurnCost: promotion?.turnCost)
    }
}
