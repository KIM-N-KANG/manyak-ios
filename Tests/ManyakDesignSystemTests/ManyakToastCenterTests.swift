import ManyakTesting
import Testing

@testable import ManyakDesignSystem

@MainActor
@Suite("토스트")
struct ManyakToastCenterTests {
    private let clock = ManualClock()

    private func makeCenter() -> ManyakToastCenter {
        ManyakToastCenter { [clock] in try await clock.sleep(for: $0) }
    }

    @Test("짧은 표시는 2초 뒤에 사라진다")
    func shortToastHidesAfterTwoSeconds() async {
        let center = makeCenter()
        center.show("저장했어요")
        #expect(center.current?.message == "저장했어요")
        #expect(await waitUntil { clock.pendingSleepCount == 1 })

        clock.advance(by: .milliseconds(1999))
        #expect(center.current != nil)
        clock.advance(by: .milliseconds(1))
        #expect(await waitUntil { center.current == nil })
    }

    @Test("긴 표시는 3.5초 동안 남는다")
    func longToastStaysThreeAndHalfSeconds() async {
        let center = makeCenter()
        center.show("잠시 후 다시 시도해주세요", length: .long)
        #expect(await waitUntil { clock.pendingSleepCount == 1 })

        clock.advance(by: .seconds(3))
        #expect(center.current != nil)
        clock.advance(by: .milliseconds(500))
        #expect(await waitUntil { center.current == nil })
    }

    @Test("새 토스트는 지금 토스트를 바로 대체하고 표시 시간을 새로 센다")
    func newToastReplacesCurrent() async {
        let center = makeCenter()
        center.show("첫 번째")
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        clock.advance(by: .milliseconds(1500))

        center.show("두 번째")
        #expect(center.current?.message == "두 번째")
        #expect(await waitUntil { clock.pendingSleepCount == 1 })

        clock.advance(by: .milliseconds(1000))
        #expect(center.current?.message == "두 번째")
        clock.advance(by: .milliseconds(1000))
        #expect(await waitUntil { center.current == nil })
    }
}
