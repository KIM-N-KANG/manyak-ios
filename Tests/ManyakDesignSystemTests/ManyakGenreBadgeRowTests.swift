import Testing

@testable import ManyakDesignSystem

@MainActor
@Suite("장르 뱃지 줄")
struct ManyakGenreBadgeRowTests {
    @Test("모두 들어가면 접지 않는다")
    func showsAllWhenFits() {
        #expect(ManyakGenreBadgeRow.visibleBadgeCount(widths: [40, 40], gap: 4, overflowWidth: 30, maxWidth: 84) == 2)
    }

    @Test("넘치면 +N 자리를 남길 수 있는 지점까지만 보인다")
    func leavesRoomForOverflow() {
        // 40 + 4 + 40 = 84, 다음 뱃지를 더하면 넘친다. +N(30)을 붙이려면 40 + 4 + 30 = 74까지만 들어간다.
        #expect(
            ManyakGenreBadgeRow.visibleBadgeCount(widths: [40, 40, 40], gap: 4, overflowWidth: 30, maxWidth: 100) == 1
        )
        #expect(
            ManyakGenreBadgeRow.visibleBadgeCount(widths: [40, 40, 40], gap: 4, overflowWidth: 30, maxWidth: 118) == 2
        )
    }

    @Test("하나도 들어가지 않는 폭에서도 하나는 보인다")
    func keepsAtLeastOne() {
        #expect(
            ManyakGenreBadgeRow.visibleBadgeCount(widths: [200, 40], gap: 4, overflowWidth: 30, maxWidth: 100) == 1
        )
    }

    @Test("+N 문구는 접힌 개수를 쓴다")
    func overflowLabel() {
        #expect(ManyakGenreBadgeRow.overflowLabel(3) == "+3")
    }
}
