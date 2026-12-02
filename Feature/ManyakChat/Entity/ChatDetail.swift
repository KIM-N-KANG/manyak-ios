import Foundation
import ManyakDesignSystem

/// 채팅방 하나의 서버 상세입니다. 확정 턴의 기준이며 클라이언트의 진행 중 응답과 따로 둡니다.
public struct ChatDetail: Equatable, Sendable {
    public let id: String
    /// 참조 스토리입니다. 스토리가 지워졌으면 없습니다.
    public let storyId: String?
    /// 공백을 지운 스토리 제목입니다. 지워졌거나 비어 있으면 없고 화면이 "삭제된 스토리"로 대신합니다.
    public let storyTitle: String?
    public let prologue: String
    /// 확정 턴입니다. 서버 순서를 그대로 둡니다.
    public let turns: [ChatTurn]
    /// 턴이 없을 때 쓰는 처음 추천 입력입니다.
    public let suggestedInputs: [String]
    public let generatingTurn: GeneratingTurn?
    /// 이 채팅에 적용한 모델 코드입니다. 모르면 없습니다.
    public let model: String?
    public let longResponse: Bool

    public init(
        id: String,
        storyId: String?,
        storyTitle: String?,
        prologue: String,
        turns: [ChatTurn],
        suggestedInputs: [String],
        generatingTurn: GeneratingTurn?,
        model: String?,
        longResponse: Bool
    ) {
        self.id = id
        self.storyId = storyId
        self.storyTitle = storyTitle
        self.prologue = prologue
        self.turns = turns
        self.suggestedInputs = suggestedInputs
        self.generatingTurn = generatingTurn
        self.model = model
        self.longResponse = longResponse
    }

    /// 프롤로그나 확정 응답의 이미지 마커 가운데 이 주소가 있는지입니다. 다시 읽은 상세에서 사라진 그림의 뷰어를 닫습니다.
    public func contains(imageURL url: URL) -> Bool {
        ([prologue] + turns.map(\.aiOutput)).contains { text in
            ManyakPassage.segments(text).contains { segment in
                switch segment {
                case .text: false
                case .characterImage(_, let marker), .sceneImage(let marker):
                    ManyakImageURL.characterImage(marker) == url
                }
            }
        }
    }

    /// 참조 스토리 ID와 공백이 아닌 제목이 모두 있을 때만 새 채팅과 신고를 둡니다.
    public var hasStory: Bool {
        storyId != nil && storyTitle != nil
    }
}

/// 확정된 턴 하나입니다. 사용자 입력과 AI 응답이 함께 저장됩니다.
public struct ChatTurn: Equatable, Sendable, Identifiable {
    public let id: Int64
    public let userInput: String
    public let aiOutput: String
    public let choices: [String]
    /// 이 턴에서 도달한 엔딩 이름입니다. 서버가 확정한 턴에만 있습니다.
    public let reachedEnding: String?

    public init(id: Int64, userInput: String, aiOutput: String, choices: [String], reachedEnding: String?) {
        self.id = id
        self.userInput = userInput
        self.aiOutput = aiOutput
        self.choices = choices
        self.reachedEnding = reachedEnding
    }
}

/// 서버가 아직 만들고 있는 생성입니다. 진입이나 확인에서 이 값이 있으면 같은 생성을 이어받습니다.
public struct GeneratingTurn: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        /// 이어쓰기입니다. `userInput`을 사용자 버블로 보입니다.
        case `continue`
        /// 재생성입니다. `targetTurnId` 자리에 진행 블록을 둡니다.
        case regenerate
        /// 입력 수정입니다. `targetTurnId` 자리에 고친 입력과 진행 블록을 두고 그 뒤 턴을 숨깁니다.
        case edit
    }

    public let kind: Kind
    public let userInput: String?
    public let targetTurnId: Int64?
    public let generationId: String?

    public init(kind: Kind, userInput: String?, targetTurnId: Int64?, generationId: String?) {
        self.kind = kind
        self.userInput = userInput
        self.targetTurnId = targetTurnId
        self.generationId = generationId
    }
}

extension String {
    /// 공백과 줄바꿈뿐이거나 비었는지입니다. 그런 본문은 블록을 그리지 않습니다.
    var isBlank: Bool {
        allSatisfy(\.isWhitespace)
    }
}

/// 고를 수 있는 채팅 모델입니다. 목록, 이름과 가격은 서버가 정하며 `code`가 상세의 모델 값과 같습니다.
public struct ChatModel: Equatable, Sendable {
    public let code: String
    public let name: String
    /// 턴 하나의 정가입니다. 받지 못했으면 없고 비용을 확정하지 않습니다.
    public let turnCost: Int?
    /// 회원에게 진행 중인 할인가입니다. 서버가 진행 중일 때만 줍니다.
    public let promotionTurnCost: Int?

    public init(code: String, name: String, turnCost: Int? = nil, promotionTurnCost: Int? = nil) {
        self.code = code
        self.name = name
        self.turnCost = turnCost
        self.promotionTurnCost = promotionTurnCost
    }

    /// 지금 턴 하나에 내는 가격입니다. 할인 중이면 할인가입니다.
    var chargedTurnCost: Int? {
        promotionTurnCost ?? turnCost
    }
}
