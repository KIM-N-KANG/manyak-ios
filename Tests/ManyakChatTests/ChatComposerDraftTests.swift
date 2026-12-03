import SwiftUI
import Testing

@testable import ManyakChat

@Suite("작성 중인 입력")
struct ChatComposerDraftTests {
    private func blocks(_ draft: ChatComposerDraft) -> [String] {
        draft.blocks.map { "\($0.kind == .situation ? "상황" : "대사"):\($0.text)" }
    }

    @Test("블럭은 칸마다 공백을 지우고 빈 칸을 빼며 상황을 별표로 감싸 빈 줄로 잇는다")
    func serializesBlocks() {
        var draft = ChatComposerDraft()
        draft.updateBlock(id: 1, text: "  문이 열린다 ")
        draft.updateBlock(id: 2, text: "누구세요?")
        draft.addBlock(.situation)
        #expect(draft.userInput == "*문이 열린다*\n\n누구세요?")
        #expect(draft.hasInput)
        draft.updateBlock(id: 1, text: " ")
        draft.updateBlock(id: 2, text: "\n")
        #expect(!draft.hasInput)
    }

    @Test("순번은 종류마다 1부터 세고 칸을 지워도 다른 칸의 ID와 입력은 그대로다")
    func ordinalsAndIdentity() {
        var draft = ChatComposerDraft()
        draft.addBlock(.situation)
        draft.addBlock(.dialogue)
        #expect(draft.ordinals == [1: 1, 2: 1, 3: 2, 4: 2])
        draft.updateBlock(id: 3, text: "셋째")
        draft.removeBlock(id: 2)
        #expect(draft.blocks.map(\.id) == [1, 3, 4])
        #expect(draft.blocks.first { $0.id == 3 }?.text == "셋째")
        #expect(draft.ordinals[4] == 1)
        draft.addBlock(.dialogue)
        #expect(draft.blocks.last?.id == 5)
    }

    @Test("50칸에서 더 추가하지 않고 일반 입력에서는 칸을 추가하지 않는다")
    func blockLimit() {
        var draft = ChatComposerDraft()
        for _ in 0..<60 { draft.addBlock(.dialogue) }
        #expect(draft.blocks.count == ChatComposerDraft.maxBlocks)
        #expect(!draft.canAddBlock)
        var plain = ChatComposerDraft(mode: .plain)
        plain.addBlock(.situation)
        #expect(plain.blocks.isEmpty)
    }

    @Test("일반에서 블럭으로 바꾸면 서술 강조는 상황 칸, 굵게는 표기째 대사 칸이고 넘쳐도 자르지 않는다")
    func convertsPlainToBlocks() {
        var draft = ChatComposerDraft(mode: .plain)
        draft.updatePlain("그는 *문을 연다* **안녕** 하고 말했다\n\n*고개를 든다*")
        draft.convert(to: .block)
        #expect(blocks(draft) == ["대사:그는", "상황:문을 연다", "대사:**안녕** 하고 말했다", "상황:고개를 든다"])
        #expect(draft.plainText.isEmpty)
        var long = ChatComposerDraft(mode: .plain)
        long.updatePlain((0..<60).map { "*상황 \($0)*" }.joined(separator: " "))
        long.convert(to: .block)
        #expect(long.blocks.count == 60)
        #expect(!long.canAddBlock)
    }

    @Test("블럭에서 일반으로 바꾸면 공백 한 칸으로 잇고 빈 일반 입력은 기본 두 칸이 된다")
    func convertsBlocksToPlain() {
        var draft = ChatComposerDraft()
        draft.updateBlock(id: 1, text: "문이 열린다")
        draft.updateBlock(id: 2, text: "누구세요?")
        let revision = draft.revision
        draft.convert(to: .plain)
        #expect(draft.plainText == "*문이 열린다* 누구세요?")
        #expect(draft.blocks.isEmpty)
        #expect(draft.revision == revision + 1)
        draft.updatePlain("")
        draft.convert(to: .block)
        #expect(blocks(draft) == ["상황:", "대사:"])
    }

    @Test("추천 채우기는 블럭을 통째로 바꾸고 보낸 뒤 비우면 모드를 유지한다")
    func fillAndClear() {
        var draft = ChatComposerDraft()
        draft.addBlock(.dialogue)
        draft.fill(with: "*주변을 살핀다* 여기 누구 있어요?")
        #expect(blocks(draft) == ["상황:주변을 살핀다", "대사:여기 누구 있어요?"])
        draft.clear()
        #expect(blocks(draft) == ["상황:", "대사:"])
        var plain = ChatComposerDraft(mode: .plain)
        plain.fill(with: "추천")
        #expect(plain.plainText == "추천")
        plain.clear()
        #expect(plain.mode == .plain && plain.plainText.isEmpty)
    }

    @Test("추천은 블럭으로 나눴다 이은 모양으로 맞춘다")
    func normalizesSuggestion() {
        #expect(ChatComposerDraft.normalized("*상황* 대사") == "*상황*\n\n대사")
    }

    @Test("상황 추가는 선택한 글자를 감싸고 선택이 없으면 빈 표기 사이에 커서를 둔다")
    func emphasisInsertion() {
        let text = "문을 연다"
        let range = text.index(text.startIndex, offsetBy: 3)..<text.endIndex
        let wrapped = ChatEmphasisInsertion.wrap(text, range: range)
        #expect(wrapped.text == "문을 *연다*")
        #expect(String(wrapped.text[wrapped.selection]) == "연다")
        let empty = ChatEmphasisInsertion.wrap("", range: "".startIndex..<"".endIndex)
        #expect(empty.text == "**")
        #expect(empty.text.distance(from: empty.text.startIndex, to: empty.selection.lowerBound) == 1)
        #expect(empty.selection.isEmpty)
    }

    @Test("상황 추가는 커서 자리, 선택 범위, 커서가 없으면 끝에 넣고 표기 안쪽을 가리킨다")
    func emphasisInsertionFollowsSelection() {
        func inserted(_ text: String, _ selection: TextSelection?) -> String {
            let result = ChatEmphasisInsertion.wrap(text, selection: selection)
            let lower = result.text.distance(from: result.text.startIndex, to: result.selection.lowerBound)
            let upper = result.text.distance(from: result.text.startIndex, to: result.selection.upperBound)
            return "\(result.text) \(lower)..<\(upper)"
        }
        let text = "문을 연다"
        // 글 가운데의 커서: 그 자리에 빈 표기를 넣고 커서는 두 별표 사이
        let middle = text.index(text.startIndex, offsetBy: 2)
        #expect(inserted(text, TextSelection(insertionPoint: middle)) == "문을** 연다 3..<3")
        // 선택 범위: 감싸고 감싼 글자를 다시 선택
        let word = text.index(text.startIndex, offsetBy: 3)..<text.endIndex
        #expect(inserted(text, TextSelection(range: word)) == "문을 *연다* 4..<6")
        // 커서를 둔 적 없음: 끝
        #expect(inserted(text, nil) == "문을 연다** 6..<6")
        // 바꾸기 전 글자의 선택이 지금 글자 밖: 끝
        let longer = "문을 활짝 연다"
        #expect(inserted("문", TextSelection(insertionPoint: longer.endIndex)) == "문** 2..<2")
        // 공백 없는 한글 가운데의 커서: 입력칸이 읽는 UTF-16 위치도 두 별표 사이
        let korean = "가나다라"
        let caret = TextSelection(insertionPoint: korean.index(korean.startIndex, offsetBy: 2))
        let result = ChatEmphasisInsertion.wrap(korean, selection: caret)
        #expect(result.text == "가나**다라")
        #expect(result.selection.lowerBound.utf16Offset(in: result.text) == 3)
        // 입력칸은 저장된 위치 값을 UTF-16 칸 수로 읽으므로 한글이 든 결과는 UTF-8로 저장되면 안 된다
        #expect(result.text.utf8.withContiguousStorageIfAvailable { _ in true } == nil)
    }

    @Test("지운 칸의 ID는 다시 쓰지 않고 통째로 바꾼 칸도 쓴 적 없는 ID를 받는다")
    func neverReusesBlockIds() {
        var draft = ChatComposerDraft()
        draft.addBlock(.dialogue)
        draft.removeBlock(id: 3)
        draft.addBlock(.situation)
        #expect(draft.blocks.map(\.id) == [1, 2, 4])
        draft.fill(with: "*상황* 대사")
        let filled = draft.blocks.map(\.id)
        #expect(Set(filled).isDisjoint(with: [1, 2, 3, 4]))
        draft.clear()
        #expect(Set(draft.blocks.map(\.id)).isDisjoint(with: filled))
    }

    @Test("되살리면 보낸 내용을 지금 모드로 옮기고 revision을 올리며 칸에 쓴 적 없는 ID를 준다")
    func restore() {
        var sent = ChatComposerDraft()
        sent.updateBlock(id: 1, text: "문이 열린다")
        sent.updateBlock(id: 2, text: "누구세요?")
        var block = sent
        block.clear()
        let cleared = Set(block.blocks.map(\.id))
        block.restore(sent)
        #expect(blocks(block) == ["상황:문이 열린다", "대사:누구세요?"])
        #expect(block.revision > sent.revision)
        #expect(Set(block.blocks.map(\.id)).isDisjoint(with: cleared.union([1, 2])))
        var plain = ChatComposerDraft(mode: .plain)
        plain.restore(sent)
        #expect(plain.mode == .plain)
        #expect(plain.plainText == "*문이 열린다* 누구세요?")
    }
}
