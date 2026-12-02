import Foundation

/// 추천 묶음입니다. 처음 추천은 원본 턴이 없습니다.
struct ChatSuggestions: Equatable, Sendable {
    let items: [String]
    let sourceTurnId: Int64?
    /// 추천 위에 사용 안내를 둡니다. 턴이 없는 방의 처음 추천에만 둡니다.
    var showsHint = false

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
    /// 입력을 고치는 턴의 사용자 입력 자리입니다. 편집기만 그리고 응답은 뒤따르는 `response`가 그립니다.
    /// 키보드가 바뀔 때 편집기만 키보드 위로 올리려고 응답과 나눕니다.
    case editor(ChatTurn)
    /// 입력을 고치는 턴의 응답과 턴 아래 버튼입니다.
    case response(ChatTurn)
    case generation(ChatGenerationView)
    /// 재생성 중인 턴입니다. 사용자 입력은 그대로 두고 응답 자리만 진행 블록입니다.
    case regenerating(ChatTurn, ChatGenerationView)
    case suggestions(ChatSuggestions, progress: ChatChoicesProgress?)

    var id: String {
        switch self {
        case .aiNotice: "notice"
        case .prologue: "prologue"
        case .turn(let turn), .editor(let turn): "turn-\(turn.id)"
        case .response(let turn): "response-\(turn.id)"
        case .generation: "generation"
        case .regenerating(let turn, _): "turn-\(turn.id)"
        case .suggestions: "suggestions"
        }
    }
}

extension ChatRoomState {
    /// 대화 영역에 그릴 항목입니다. AI 생성 안내, 프롤로그, 턴 순서입니다.
    var transcript: [ChatTranscriptItem] {
        guard let detail else { return [] }
        var items: [ChatTranscriptItem] = [.aiNotice]
        if !detail.prologue.isBlank { items.append(.prologue(detail.prologue)) }
        var placed = false
        for turn in detail.turns {
            switch generation?.kind {
            case .regenerate(let id) where id == turn.id:
                // 재생성은 사용자 입력을 두고 그 턴의 응답 자리에 진행 블록을 둡니다.
                if let generation { items.append(.regenerating(turn, generation)) }
                placed = true
            case .edit(let id) where id == turn.id:
                // 입력 수정은 고친 턴 자리에 진행 블록을 두고 그 뒤 턴은 화면에서만 숨깁니다.
                if let generation { items.append(.generation(generation)) }
                return items
            default:
                if editing?.turnId == turn.id {
                    items.append(.editor(turn))
                    items.append(.response(turn))
                } else {
                    items.append(.turn(turn))
                }
            }
        }
        if let generation {
            // 대상 턴을 목록에서 찾지 못한 재생성과 입력 수정도 진행 블록이 보이도록 끝에 둡니다.
            if !placed { items.append(.generation(generation)) }
        } else if suggestions.hasCandidate || visibleChoicesProgress != nil {
            items.append(.suggestions(suggestions, progress: visibleChoicesProgress))
        }
        return items
    }
}

extension ChatRoomState {
    /// 지금 보일 추천입니다. 턴이 없으면 처음 추천을 설정과 관계없이 쓰고, 턴이 있으면 추천이 켜져 있을 때 마지막 턴의 추천입니다.
    var suggestions: ChatSuggestions {
        guard let detail else { return ChatSuggestions(items: [], sourceTurnId: nil) }
        guard let last = detail.turns.last else {
            return ChatSuggestions(items: detail.suggestedInputs, sourceTurnId: nil, showsHint: showsChoicesHint)
        }
        return ChatSuggestions(items: choicesEnabled ? last.choices : [], sourceTurnId: last.id)
    }

    /// 마지막 턴의 추천 진행 상태입니다. 추천이 꺼져 있거나 대상이 마지막 턴이 아니면 보이지 않습니다.
    var visibleChoicesProgress: ChatChoicesProgress? {
        guard choicesEnabled, let progress = choicesProgress, progress.turnId == detail?.turns.last?.id else {
            return nil
        }
        return progress
    }

    /// 입력이 비었을 때 무작위로 보낼 추천이 있는지입니다. 추천이 꺼져 있으면 `nil`이라 전송 버튼은 무작위 전송이 아닙니다.
    var randomSendAvailability: Bool? {
        choicesEnabled ? suggestions.hasCandidate : nil
    }
}
