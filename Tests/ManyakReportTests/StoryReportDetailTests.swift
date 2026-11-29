import Testing

@testable import ManyakReport

@Suite("신고 상세의 UTF-16 상한과 전송 변환")
struct StoryReportDetailTests {
    private func ascii(_ count: Int) -> String {
        String(repeating: "a", count: count)
    }

    /// Swift의 `==`는 정규 등가로 비교하므로 조합형과 완성형 한글을 구분하려면 코드 단위로 비교합니다.
    private func units(_ text: String) -> [UInt16] {
        Array(text.utf16)
    }

    @Test("500 단위까지는 그대로 두고 넘는 부분만 자른다")
    func keepsUpToLimit() {
        #expect(StoryReportDetail.limited(ascii(500)) == ascii(500))
        #expect(StoryReportDetail.limited(ascii(501)) == ascii(500))
    }

    @Test("이모지 하나는 2 단위로 센다")
    func countsEmojiAsUTF16() {
        #expect(StoryReportDetail.length(of: "👍") == 2)
        #expect(StoryReportDetail.length(of: "가👍") == 3)
    }

    @Test("경계에 걸친 이모지는 나누지 않고 통째로 뺀다", arguments: ["👍", "👨‍👩‍👧", "🇰🇷", "e\u{301}"])
    func dropsCharacterCrossingLimit(character: String) {
        let units = character.utf16.count
        let fits = ascii(500 - units) + character
        let crosses = ascii(500 - units + 1) + character

        #expect(StoryReportDetail.limited(fits) == fits)
        #expect(StoryReportDetail.limited(crosses) == ascii(500 - units + 1))
    }

    @Test("이모지가 섞인 긴 글을 붙여넣으면 500 단위 안의 온전한 글자까지만 남긴다")
    func limitsPastedMixedText() {
        let pasted = String(repeating: "신고👍 ", count: 200)

        let limited = StoryReportDetail.limited(pasted)

        #expect(StoryReportDetail.length(of: limited) <= 500)
        #expect(pasted.hasPrefix(limited))
        #expect(StoryReportDetail.length(of: limited + pasted.dropFirst(limited.count).prefix(1)) > 500)
    }

    @Test("경계에서 한글을 조합하는 동안 앞 글자를 깨지 않는다")
    func keepsHangulCompositionAtLimit() {
        let base = ascii(499)
        var detail = ""
        for typed in ["ㅎ", "하", "한"] {
            detail = StoryReportDetail.limited(base + typed)
            #expect(detail == base + typed)
        }

        // 다음 글자의 첫 자모가 상한을 넘으면 그 자모만 빠지고 조합을 마친 글자는 남습니다.
        detail = StoryReportDetail.limited(base + "한ㄱ")

        #expect(detail == base + "한")
        #expect(StoryReportDetail.length(of: detail) == 500)
    }

    @Test("조합형 한글 한 글자는 자모 단위로 나누지 않는다")
    func keepsDecomposedHangulWhole() {
        let decomposed = "\u{1112}\u{1161}\u{11AB}"

        #expect(StoryReportDetail.length(of: decomposed) == 3)
        #expect(units(StoryReportDetail.limited(ascii(497) + decomposed)) == units(ascii(497) + decomposed))
        #expect(units(StoryReportDetail.limited(ascii(498) + decomposed)) == units(ascii(498)))
    }

    @Test("공백과 줄바꿈뿐인 상세는 nil로 보낸다", arguments: ["", " ", "\n", "  \n\t", "\r\n", "\u{3000}"])
    func blankDetailIsNil(detail: String) {
        #expect(StoryReportDetail.payload(detail) == nil)
    }

    @Test("그 밖의 상세는 앞뒤 공백을 포함해 쓴 그대로 보낸다")
    func keepsWrittenDetail() {
        #expect(StoryReportDetail.payload("  내용\n") == "  내용\n")
    }
}
