import Foundation
import ManyakTesting
import Testing

@testable import ManyakCredit

@Suite("무료 충전 탭의 출석 버튼과 회원 정보 재조회 계기")
struct AttendanceRuleTests {
    @Test(
        "출석을 마쳤으면 출석 완료, 모르면 출석 하기이며 둘 다 비활성이고 요청 중에는 잠근다",
        arguments: [
            (Bool?.some(false), false, AttendanceButton.available, true),
            (nil, false, .unknown, false),
            (true, false, .attended, false),
            (false, true, .claiming, false),
            (nil, true, .claiming, false),
        ]
    )
    func attendanceButton(attendedToday: Bool?, isClaiming: Bool, expected: AttendanceButton, isEnabled: Bool) {
        let button = AttendanceButton(attendedToday: attendedToday, isClaiming: isClaiming)
        #expect(button == expected)
        #expect(button.isEnabled == isEnabled)
    }

    @Test("첫 로드와 포그라운드 복귀는 직전 성공 뒤 5초 안이면 생략하고 당겨서 새로고침과 출석 성공 뒤에는 읽는다")
    func automaticRefreshInterval() {
        let clock = ManualClock()
        var schedule = MemberCreditRefreshSchedule()
        #expect(schedule.shouldRefresh(.firstLoad, at: clock.continuousNow()))

        schedule.recordSuccess(at: clock.continuousNow())
        clock.advance(by: .seconds(4))
        #expect(schedule.shouldRefresh(.foreground, at: clock.continuousNow()) == false)
        #expect(schedule.shouldRefresh(.firstLoad, at: clock.continuousNow()) == false)
        #expect(schedule.shouldRefresh(.pullToRefresh, at: clock.continuousNow()))
        #expect(schedule.shouldRefresh(.attendanceSucceeded, at: clock.continuousNow()))

        clock.advance(by: .seconds(1))
        #expect(schedule.shouldRefresh(.foreground, at: clock.continuousNow()))
    }

    @Test("KST 자정을 넘겨 기기 시각이 바뀌어도 간격은 단조 시계로 재고 5초가 지나면 다시 읽는다")
    func midnightAndWallClockChange() throws {
        // 2026-11-29 23:59:58 KST
        let clock = ManualClock(now: try Date("2026-11-29T14:59:58Z", strategy: .iso8601))
        var schedule = MemberCreditRefreshSchedule()
        schedule.recordSuccess(at: clock.continuousNow())

        clock.setWallTime(try Date("2026-12-01T00:00:00Z", strategy: .iso8601))
        #expect(schedule.shouldRefresh(.foreground, at: clock.continuousNow()) == false)

        clock.advance(by: .seconds(5))
        #expect(schedule.shouldRefresh(.foreground, at: clock.continuousNow()))
    }
}
