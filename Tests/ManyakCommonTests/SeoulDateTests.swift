import Foundation
import ManyakCommon
import Testing

@Suite("Asia/Seoul 절대 날짜")
struct SeoulDateTests {
    @Test(
        "UTC 시각을 한국 날짜로 바꾼다",
        arguments: [
            ("2026-11-28T14:59:59Z", "2026-11-28"),
            ("2026-11-28T15:00:00Z", "2026-11-29"),
            ("2026-12-31T15:30:00Z", "2027-01-01"),
        ]
    )
    func convertsUTCToSeoulDay(utc: String, expected: String) throws {
        let date = try Date(utc, strategy: .iso8601)

        #expect(SeoulDate.dayString(from: date) == expected)
    }
}
