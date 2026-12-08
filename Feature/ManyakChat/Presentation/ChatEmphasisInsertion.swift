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
    ///
    /// 돌려주는 글자는 UTF-16으로 저장된 문자열이고 선택도 그 문자열에서 잡습니다. 입력칸(`TextField(text:selection:)`)은
    /// 선택 위치를 UTF-16 칸 수로 읽는데, Swift가 이어 붙여 만든 문자열의 위치는 UTF-8 칸 수입니다. 한글이 앞에 있으면
    /// 위치가 글 끝을 넘어 커서가 끝으로 갑니다(iOS 27.2 시뮬레이터에서 영문은 맞고 한글만 끝으로 감을 확인).
    /// 돌려준 글자를 고치면 다시 UTF-8로 저장되어 선택 위치가 어긋나므로 그대로 입력칸에 넘깁니다.
    static func wrap(_ text: String, range: Range<String.Index>) -> Result {
        let lower = text.utf16.distance(from: text.startIndex, to: range.lowerBound)
        let selected = String(text[range])
        let joined = String(text[..<range.lowerBound]) + "*" + selected + "*" + String(text[range.upperBound...])
        let result = NSString(string: joined) as String
        let start = result.utf16.index(result.startIndex, offsetBy: lower + 1)
        let end = result.utf16.index(start, offsetBy: selected.utf16.count)
        return Result(text: result, selection: start..<end)
    }
}
