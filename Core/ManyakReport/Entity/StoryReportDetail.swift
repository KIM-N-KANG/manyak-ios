/// 신고 상세의 길이 상한과 전송 변환입니다.
///
/// 서버는 길이를 UTF-16 코드 단위로 검사하므로 화면의 상한과 글자 수 표시도 같은 단위로 셉니다.
/// Swift `String.count`는 보이는 글자 단위라 이모지가 섞이면 서버 기준보다 적게 셉니다.
public enum StoryReportDetail {
    public static let maxLength = 500

    /// 화면의 글자 수 표시에 쓰는 길이입니다.
    public static func length(of detail: String) -> Int {
        detail.utf16.count
    }

    /// 상한을 넘는 부분을 마지막 온전한 글자 뒤에서 자릅니다.
    /// 글자 단위로 자르므로 이모지, 결합 문자와 조합형 한글이 코드 단위 중간에서 나뉘지 않습니다.
    public static func limited(_ detail: String) -> String {
        guard length(of: detail) > maxLength else { return detail }
        var used = 0
        var end = detail.startIndex
        for character in detail {
            let units = character.utf16.count
            guard used + units <= maxLength else { break }
            used += units
            end = detail.index(after: end)
        }
        return String(detail[..<end])
    }

    /// 요청에 싣는 값입니다. 공백과 줄바꿈뿐이면 작성하지 않은 것과 같아 `nil`이고, 그 밖에는 쓴 그대로 보냅니다.
    public static func payload(_ detail: String) -> String? {
        detail.allSatisfy(\.isWhitespace) ? nil : detail
    }
}
