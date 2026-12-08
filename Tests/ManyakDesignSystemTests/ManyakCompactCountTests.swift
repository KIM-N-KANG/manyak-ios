import Testing

@testable import ManyakDesignSystem

@Suite("표지 뱃지 수 줄임")
struct ManyakCompactCountTests {
    @Test(
        "1000부터 단위를 붙이고 소수 첫째 자리 아래를 버린다",
        arguments: [
            (-3, "0"), (999, "999"), (1_000, "1K"), (1_234, "1.2K"), (1_999, "1.9K"), (1_000_000, "1M"),
            (1_250_000, "1.2M"), (2_000_000_000, "2B"),
        ]
    )
    func formats(count: Int, expected: String) {
        #expect(ManyakCompactCount.format(count) == expected)
    }
}
