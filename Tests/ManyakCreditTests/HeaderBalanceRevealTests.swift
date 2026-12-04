import CoreGraphics
import Testing

@testable import ManyakCredit

/// 숫자 줄 높이 32pt, 헤더 아래 끝 100pt입니다. 글자는 줄의 가운데 절반(아래 끝이 124pt에서 108pt 사이)입니다.
@Suite("이프 충전 헤더 잔액이 나타나는 정도")
struct HeaderBalanceRevealTests {
    private let barTop: CGFloat = 100
    private let lineHeight: CGFloat = 32

    private func progress(_ amountBottom: CGFloat) -> Double {
        HeaderBalanceReveal.progress(amountBottom: amountBottom, barTop: barTop, lineHeight: lineHeight)
    }

    @Test("숫자 글자가 헤더 아래 끝에 닿기 전에는 숨긴다", arguments: [CGFloat(300), 132, 124])
    func hiddenBeforeTouching(amountBottom: CGFloat) {
        #expect(progress(amountBottom) == 0)
    }

    @Test("숫자 글자가 헤더 뒤로 들어가면 다 보인다", arguments: [CGFloat(108), 100, -500])
    func shownAfterPassing(amountBottom: CGFloat) {
        #expect(progress(amountBottom) == 1)
    }

    @Test("들어가는 동안은 들어간 만큼 이어서 나타난다")
    func followsScrollInBetween() {
        #expect(progress(120) == 0.25)
        #expect(progress(116) == 0.5)
    }
}
