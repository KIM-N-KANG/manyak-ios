import Foundation

/// 추천 묶음입니다. 처음 추천은 원본 턴이 없습니다.
struct ChatSuggestions: Equatable, Sendable {
    let items: [String]
    let sourceTurnId: Int64?

    var hasCandidate: Bool {
        items.contains { !$0.isBlank }
    }
}

/// 추천 생성의 진행입니다. 늦게 끝난 요청이 다른 턴의 상태를 덮지 않게 대상 턴에 묶습니다.
public enum ChatChoicesProgress: Equatable, Sendable {
    case loading(turnId: Int64)
    case failed(turnId: Int64)

    var turnId: Int64 {
        switch self {
        case .loading(let id), .failed(let id): id
        }
    }
}

enum ChatRoomContent: Equatable {
    case loading
    case failed
    case room
}

/// 대화 영역의 항목 하나입니다. 스크롤 위치를 잡을 때 같은 항목을 같은 ID로 찾습니다.
enum ChatTranscriptItem: Equatable, Identifiable {
    case aiNotice
    case prologue(String)
    case turn(ChatTurn)
    case generation(ChatGenerationView)
    /// 재생성 중인 턴입니다. 사용자 입력은 그대로 두고 응답 자리만 진행 블록입니다.
    case regenerating(ChatTurn, ChatGenerationView)
    case suggestions(ChatSuggestions, progress: ChatChoicesProgress?)

    var id: String {
        switch self {
        case .aiNotice: "notice"
        case .prologue: "prologue"
        case .turn(let turn): "turn-\(turn.id)"
        case .generation: "generation"
        case .regenerating(let turn, _): "turn-\(turn.id)"
        case .suggestions: "suggestions"
        }
    }
}
