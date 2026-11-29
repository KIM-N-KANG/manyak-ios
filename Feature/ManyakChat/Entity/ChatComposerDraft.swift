import Foundation
import ManyakDesignSystem

/// 입력 방식입니다. 기기 suite `chat_input_mode`에 원시 값으로 저장합니다.
public enum ChatInputMode: String, Equatable, Sendable {
    /// 상황과 대사를 칸으로 나눠 입력합니다. 기본값입니다.
    case block = "BLOCK"
    case plain = "PLAIN"
}

/// 블럭 입력의 칸 하나입니다. ID는 위치가 아니라 칸의 정체성이라 가운데 칸을 지워도 아래 칸의 입력이 밀려 붙지 않습니다.
public struct ChatInputBlock: Equatable, Sendable, Identifiable {
    public enum Kind: Equatable, Sendable {
        case situation
        case dialogue
    }

    public let id: Int
    public let kind: Kind
    public var text: String

    public init(id: Int, kind: Kind, text: String = "") {
        self.id = id
        self.kind = kind
        self.text = text
    }
}

/// 작성 중인 입력입니다. 두 모드의 값을 함께 들지 않고 모드를 바꿀 때 옮겨 담습니다.
public struct ChatComposerDraft: Equatable, Sendable {
    /// 상황과 대사를 합친 칸 수가 이 값에 닿으면 더 추가하지 않습니다. 모드 전환과 추천 채우기는 내용을 자르지 않습니다.
    public static let maxBlocks = 50
    /// 블럭 입력을 보낼 때 칸 사이를 빈 줄로 나눕니다.
    static let sendSeparator = "\n\n"

    public private(set) var mode: ChatInputMode
    public private(set) var plainText = ""
    public private(set) var blocks: [ChatInputBlock]
    /// 사용자 입력이 아닌 이유로 내용을 통째로 바꿀 때마다 오릅니다(모드 전환, 추천 채우기, 보낸 뒤 비우기, 입력 복구).
    /// 입력칸은 이 값이 바뀔 때만 내용을 다시 받아 한글 조합 중인 글자를 덮어쓰지 않습니다.
    public private(set) var revision = 0
    /// 다음에 추가할 칸의 ID입니다. 지운 칸의 ID를 다시 쓰지 않아 입력칸이 지운 칸의 글자를 이어받지 않습니다.
    private var nextBlockId = 3

    public init(mode: ChatInputMode = .block) {
        self.mode = mode
        blocks = mode == .block ? Self.defaultBlocks : []
    }

    static let defaultBlocks = [
        ChatInputBlock(id: 1, kind: .situation),
        ChatInputBlock(id: 2, kind: .dialogue),
    ]

    public var canAddBlock: Bool {
        blocks.count < Self.maxBlocks
    }

    /// 보낼 내용이 있는지입니다. 공백만 있으면 없는 것으로 봅니다.
    public var hasInput: Bool {
        switch mode {
        case .block: blocks.contains { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        case .plain: !plainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    /// 서버로 보낼 문장입니다. 블럭은 칸마다 앞뒤 공백을 지우고 빈 칸은 빼며 상황은 `*...*`로 감싸 빈 줄로 잇습니다.
    public var userInput: String {
        switch mode {
        case .block: Self.serialize(blocks, separator: Self.sendSeparator)
        case .plain: plainText.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    /// 칸마다 같은 종류끼리 1부터 센 순번입니다. 라벨에만 쓰고 보낼 문장에는 넣지 않습니다.
    public var ordinals: [Int: Int] {
        var counts: [ChatInputBlock.Kind: Int] = [:]
        var result: [Int: Int] = [:]
        for block in blocks {
            counts[block.kind, default: 0] += 1
            result[block.id] = counts[block.kind]
        }
        return result
    }

    public mutating func addBlock(_ kind: ChatInputBlock.Kind) {
        guard mode == .block, canAddBlock else { return }
        nextBlockId = max(nextBlockId, (blocks.map(\.id).max() ?? 0) + 1)
        blocks.append(ChatInputBlock(id: nextBlockId, kind: kind))
        nextBlockId += 1
    }

    public mutating func removeBlock(id: Int) {
        blocks.removeAll { $0.id == id }
    }

    public mutating func updateBlock(id: Int, text: String) {
        guard let index = blocks.firstIndex(where: { $0.id == id }) else { return }
        blocks[index].text = text
    }

    public mutating func updatePlain(_ text: String) {
        guard mode == .plain else { return }
        plainText = text
    }

    /// 모드를 바꾸며 내용을 옮깁니다. 일반에서 블럭으로는 강조를 상황 칸으로 나누고, 블럭에서 일반으로는 공백 한 칸으로 잇습니다.
    public mutating func convert(to next: ChatInputMode) {
        guard next != mode else { return }
        switch next {
        case .block:
            let parsed = Self.parse(plainText)
            replaceBlocks(parsed.isEmpty ? Self.defaultBlocks : parsed)
            plainText = ""
        case .plain:
            plainText = Self.serialize(blocks, separator: " ")
            blocks = []
        }
        mode = next
        revision += 1
    }

    /// 추천을 입력에 채웁니다. 블럭은 통째로 바꿉니다. 이어 붙이면 채우기가 추가 입력처럼 보입니다.
    public mutating func fill(with text: String) {
        switch mode {
        case .block:
            let parsed = Self.parse(text)
            replaceBlocks(parsed.isEmpty ? Self.defaultBlocks : parsed)
        case .plain:
            plainText = text
        }
        revision += 1
    }

    /// 보냈다가 실패한 입력을 되살립니다. 그사이 바뀐 모드는 지금 모드를 따릅니다.
    public mutating func restore(_ sent: ChatComposerDraft) {
        let revision = max(revision, sent.revision) + 1
        var restored = sent
        restored.nextBlockId = max(nextBlockId, sent.nextBlockId)
        restored.convert(to: mode)
        // 되살린 칸도 지금까지 쓴 적 없는 ID를 받아 화면이 지운 칸의 글자를 잇지 않게 합니다.
        restored.replaceBlocks(restored.blocks)
        self = restored
        self.revision = revision
    }

    /// 보낸 뒤 비웁니다. 모드는 그대로입니다.
    public mutating func clear() {
        plainText = ""
        replaceBlocks(mode == .block ? Self.defaultBlocks : [])
        revision += 1
    }

    /// 칸을 통째로 바꿉니다. 새 칸은 지금까지 쓴 적 없는 ID로 다시 매깁니다.
    private mutating func replaceBlocks(_ next: [ChatInputBlock]) {
        blocks = next.map { block in
            defer { nextBlockId += 1 }
            return ChatInputBlock(id: nextBlockId, kind: block.kind, text: block.text)
        }
    }

    static func serialize(_ blocks: [ChatInputBlock], separator: String) -> String {
        blocks.compactMap { block -> String? in
            let text = block.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            return block.kind == .situation ? "*\(text)*" : text
        }
        .joined(separator: separator)
    }

    /// 강조 표기를 칸으로 나눕니다. `*서술*`은 상황 칸, 그 밖은 대사 칸이며 굵게 표기는 마커째 대사에 남깁니다.
    /// 원문 순서를 지키고 빈 줄은 칸이 되지 않습니다.
    static func parse(_ text: String) -> [ChatInputBlock] {
        var blocks: [ChatInputBlock] = []
        func append(_ kind: ChatInputBlock.Kind, _ value: String) {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            blocks.append(ChatInputBlock(id: blocks.count + 1, kind: kind, text: trimmed))
        }
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            var dialogue = ""
            for run in ManyakEmphasis.runs(String(line)) {
                switch run.style {
                case .plain: dialogue += run.text
                case .bold: dialogue += "**\(run.text)**"
                case .narration:
                    append(.dialogue, dialogue)
                    dialogue = ""
                    append(.situation, run.text)
                }
            }
            append(.dialogue, dialogue)
        }
        return blocks
    }

    /// 추천을 블럭으로 나눴다가 다시 이은 모양입니다. 바로 보낸 추천도 블럭으로 보낸 것과 같은 저장 본문이 되게 합니다.
    static func normalized(_ suggestion: String) -> String {
        serialize(parse(suggestion), separator: sendSeparator)
    }
}
