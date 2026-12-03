import CoreGraphics
import Testing

@testable import ManyakDesignSystem

@Suite("드롭다운 판의 자리")
struct ManyakDropdownPlacementTests {
    /// 위 100pt부터 아래 800pt까지 쓸 수 있는 화면입니다.
    private let safe = CGRect(x: 0, y: 100, width: 400, height: 700)

    private func placement(fieldTop: CGFloat, height: CGFloat) -> DropdownPlacement {
        DropdownPlacement(
            anchor: CGRect(x: 16, y: fieldTop, width: 300, height: 48),
            safe: safe,
            gap: 4,
            margin: 16,
            size: CGSize(width: 120, height: height)
        )
    }

    private func horizontal(fieldX: CGFloat, fieldWidth: CGFloat, menuWidth: CGFloat) -> DropdownPlacement {
        DropdownPlacement(
            anchor: CGRect(x: fieldX, y: 200, width: fieldWidth, height: 48),
            safe: safe,
            gap: 4,
            margin: 16,
            size: CGSize(width: menuWidth, height: 100)
        )
    }

    @Test("아래에 다 들어가면 칸 바로 아래에 줄이지 않고 둔다")
    func below() {
        let result = placement(fieldTop: 200, height: 150)
        #expect(result.isBelow == true)
        #expect(result.minY == 252)
        #expect(result.height == 150)
    }

    @Test("아래가 모자라고 위가 넓으면 칸 바로 위에 둔다. 판의 아래 끝이 칸 위 간격에 붙는다")
    func above() {
        let result = placement(fieldTop: 700, height: 150)
        #expect(result.isBelow == false)
        #expect(result.minY == 546)
        #expect(result.height == 150)
    }

    @Test("어느 쪽에도 다 들어가지 않으면 넓은 쪽에 두고 그 공간만큼 줄여 칸을 덮지 않는다")
    func shrinks() {
        let below = placement(fieldTop: 300, height: 600)
        #expect(below.isBelow == true)
        #expect(below.minY == 352)
        #expect(below.height == 448)
        let above = placement(fieldTop: 600, height: 600)
        #expect(above.isBelow == false)
        #expect(above.minY == 100)
        #expect(above.height == 496)
    }

    @Test("선택지가 칸보다 좁으면 칸 폭 그대로 칸의 앞 끝에 맞춘다")
    func fieldWidth() {
        let result = horizontal(fieldX: 16, fieldWidth: 300, menuWidth: 120)
        #expect(result.minX == 16)
        #expect(result.width == 300)
    }

    @Test("좁은 칸이면 선택지 폭까지 넓히고, 화면 여백을 넘으면 칸의 뒤 끝에 맞춘다")
    func widensTowardLeading() {
        let fits = horizontal(fieldX: 100, fieldWidth: 70, menuWidth: 110.4)
        #expect(fits.minX == 100)
        #expect(fits.width == 111)
        let overflows = horizontal(fieldX: 314, fieldWidth: 70, menuWidth: 110)
        #expect(overflows.minX == 274)
        #expect(overflows.width == 110)
        let pastMargin = horizontal(fieldX: 300, fieldWidth: 70, menuWidth: 110)
        #expect(pastMargin.minX == 260)
    }

    @Test("선택지가 여백 안 폭보다 넓으면 그 폭으로 줄여 앞 여백에 둔다. 칸이 여백 밖이면 칸 끝까지 쓴다")
    func capsToMargins() {
        let result = horizontal(fieldX: 250, fieldWidth: 70, menuWidth: 500)
        #expect(result.minX == 16)
        #expect(result.width == 368)
        let edge = horizontal(fieldX: 314, fieldWidth: 86, menuWidth: 500)
        #expect(edge.minX == 16)
        #expect(edge.width == 384)
    }
}
