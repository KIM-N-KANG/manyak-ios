import Testing

@testable import ManyakDesignSystem

@Suite("이프 수치")
struct ManyakCreditAmountTests {
    @Test("기기 지역 설정과 관계없이 한국어 규칙으로 천 단위를 끊는다", arguments: [(0, "0"), (250, "250"), (1_234_567, "1,234,567")])
    func formatsAmount(amount: Int, text: String) {
        #expect(ManyakCreditAmount.formatted(amount) == text)
    }

    @Test("값을 모를 때의 자리표시는 0이 아니다")
    func placeholderIsNotZero() {
        #expect(ManyakCreditAmount.placeholder != ManyakCreditAmount.formatted(0))
    }
}
