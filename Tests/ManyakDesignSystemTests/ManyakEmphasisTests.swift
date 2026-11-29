import Testing

@testable import ManyakDesignSystem

@Suite("본문 강조 표기")
struct ManyakEmphasisTests {
    @Test("이중 별표는 굵게, 단일 별표는 서술 강조로 나눈다")
    func boldAndNarration() {
        #expect(
            ManyakEmphasis.runs("그는 **두 번째 시계공**이다. *믿을 수 없었다.*") == [
                ManyakEmphasisRun("그는 "),
                ManyakEmphasisRun("두 번째 시계공", .bold),
                ManyakEmphasisRun("이다. "),
                ManyakEmphasisRun("믿을 수 없었다.", .narration),
            ]
        )
    }

    @Test("표기가 없으면 한 조각이고 짝이 없거나 줄바꿈을 건너는 별표는 글자 그대로 둔다")
    func leavesUnmatchedAsIs() {
        #expect(ManyakEmphasis.runs("평범한 한 문장") == [ManyakEmphasisRun("평범한 한 문장")])
        #expect(ManyakEmphasis.runs("별 *하나만 있는 문장") == [ManyakEmphasisRun("별 *하나만 있는 문장")])
        #expect(ManyakEmphasis.runs("첫 줄 *열림\n닫힘* 둘째 줄") == [ManyakEmphasisRun("첫 줄 *열림\n닫힘* 둘째 줄")])
        #expect(ManyakEmphasis.runs("").isEmpty)
    }
}
