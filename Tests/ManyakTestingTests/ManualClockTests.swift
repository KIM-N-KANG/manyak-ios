import Foundation
import ManyakTesting
import Testing

@Suite("ManualClock")
struct ManualClockTests {
    @Test("시각을 옮기면 벽시계와 단조 시계가 같은 만큼 움직인다")
    func advanceMovesBothClocks() {
        let start = Date(timeIntervalSince1970: 1_000)
        let clock = ManualClock(now: start)
        let continuousStart = clock.continuousNow()

        clock.advance(by: .milliseconds(1_500))

        #expect(clock.now() == start.addingTimeInterval(1.5))
        #expect(continuousStart.duration(to: clock.continuousNow()) == .milliseconds(1_500))
    }

    @Test("벽시계를 바꿔도 단조 시계는 그대로다")
    func wallTimeChangeKeepsContinuousClock() {
        let clock = ManualClock(now: Date(timeIntervalSince1970: 1_000))
        let continuousStart = clock.continuousNow()

        clock.setWallTime(Date(timeIntervalSince1970: 0))

        #expect(clock.now() == Date(timeIntervalSince1970: 0))
        #expect(clock.continuousNow() == continuousStart)
    }

    @Test("sleep은 기한까지 시각을 옮겨야 끝난다")
    func sleepEndsAtDeadline() async throws {
        let clock = ManualClock()
        let sleeper = Task {
            try await clock.sleep(for: .seconds(10))
            return clock.now()
        }
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        let start = clock.now()

        clock.advance(by: .seconds(9))
        #expect(clock.pendingSleepCount == 1)
        clock.advance(by: .seconds(1))

        #expect(try await sleeper.value == start.addingTimeInterval(10))
        #expect(clock.pendingSleepCount == 0)
    }

    @Test("취소한 sleep은 CancellationError를 던지고 대기에서 빠진다")
    func cancelledSleepThrows() async {
        let clock = ManualClock()
        let sleeper = Task { try await clock.sleep(for: .seconds(10)) }
        #expect(await waitUntil { clock.pendingSleepCount == 1 })

        sleeper.cancel()

        await #expect(throws: CancellationError.self) {
            try await sleeper.value
        }
        #expect(clock.pendingSleepCount == 0)
    }
}
