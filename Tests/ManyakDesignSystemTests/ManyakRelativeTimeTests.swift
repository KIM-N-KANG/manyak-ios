import Foundation
import Testing

@testable import ManyakDesignSystem

struct ManyakRelativeTimeTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
        return calendar
    }

    @Test("웹과 같은 경계로 상대 시각을 정한다")
    func boundaries() {
        // 2027-01-15 23:00 KST
        let now = Date(timeIntervalSince1970: 1_800_000_000 + 6 * 3600)
        func at(_ minutes: Double) -> ManyakRelativeTime {
            ManyakRelativeTime(at: now.addingTimeInterval(-minutes * 60), now: now, calendar: calendar)
        }
        #expect(at(0.5) == .justNow)
        #expect(at(59) == .minutes(59))
        #expect(at(719) == .hours(11))
        #expect(at(720) == .today)
        #expect(at(1440) == .yesterday)
        #expect(at(6 * 1440) == .days(6))
        if case .date = at(7 * 1440) {} else { Issue.record("7일 이상은 날짜") }
    }
}
