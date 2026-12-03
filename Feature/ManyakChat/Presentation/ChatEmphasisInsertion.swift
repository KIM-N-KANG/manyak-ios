import SwiftUI

/// 일반 입력의 상황 추가입니다.
enum ChatEmphasisInsertion {
    /// 감싼 뒤의 글자와 표기 안쪽을 가리키는 선택 범위입니다.
    struct Result: Equatable {
        let text: String
        let selection: Range<String.Index>
    }

    /// 입력칸의 선택에 따라 감쌉니다. 선택 범위는 감싸고, 커서는 그 자리에 빈 표기를 넣습니다. 선택이 없거나 지금 글자 밖이면
    /// (바꾸기 전 글자 기준) 끝에 넣습니다.
    static func wrap(_ text: String, selection: TextSelection?) -> Result {
        var range = text.endIndex..<text.endIndex
        if case .selection(let selected) = selection?.indices,
            selected.lowerBound >= text.startIndex, selected.upperBound <= text.endIndex
        {
            range = selected
        }
        return wrap(text, range: range)
    }

    /// 범위를 `*...*`로 감쌉니다. 빈 범위면 그 자리에 빈 표기를 넣습니다.
    static func wrap(_ text: String, range: Range<String.Index>) -> Result {
        let lower = text.unicodeScalars.distance(from: text.startIndex, to: range.lowerBound)
        let selected = String(text[range])
        let result = String(text[..<range.lowerBound]) + "*" + selected + "*" + String(text[range.upperBound...])
        let start = result.unicodeScalars.index(result.startIndex, offsetBy: lower + 1)
        let end = result.unicodeScalars.index(start, offsetBy: selected.unicodeScalars.count)
        return Result(text: result, selection: start..<end)
    }
}
