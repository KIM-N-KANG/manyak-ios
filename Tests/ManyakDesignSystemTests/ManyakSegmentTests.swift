import Testing

@testable import ManyakDesignSystem

@Suite("세그먼트 칸 글자")
struct ManyakSegmentTests {
    @Test("필수 칸은 이름 뒤에 별표를 붙여 보이고 나머지 칸은 이름 그대로다")
    func displayTitle() {
        #expect(ManyakSegment("장르", isRequired: true).displayTitle == "장르 *")
        #expect(ManyakSegment("주변 인물").displayTitle == "주변 인물")
        #expect(ManyakSegment("등록", hasError: true, isRequired: true).displayTitle == "등록 *")
    }
}
