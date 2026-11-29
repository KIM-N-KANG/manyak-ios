import ManyakCommon
import ManyakTesting
import Testing

@MainActor
@Suite("MviStore 작업 핸들과 취소")
struct MviStoreTaskTests {
    @Test("같은 종류의 작업이 실행 중이면 새 요청을 무시하고 끝난 뒤에는 다시 시작한다")
    func singleFlightIgnoresWhileRunning() async {
        let clock = ManualClock()
        let store = LoadingStore(clock: clock)

        store.send(.load(1))
        store.send(.load(2))
        #expect(await waitUntil { store.state.started == [1] && clock.pendingSleepCount == 1 })
        clock.advance(by: .seconds(1))
        #expect(await waitUntil { store.state.finished == [1] })

        store.send(.load(3))
        #expect(await waitUntil { store.state.started == [1, 3] && clock.pendingSleepCount == 1 })
    }

    @Test("새로고침은 이전 작업을 취소하고 취소된 작업의 늦은 결과는 반영하지 않는다")
    func restartDropsLateResultOfCancelledTask() async {
        let clock = ManualClock()
        let store = LoadingStore(clock: clock)

        store.send(.refresh(1))
        #expect(await waitUntil { store.state.started == [1] && clock.pendingSleepCount == 1 })
        store.send(.refresh(2))
        #expect(await waitUntil { store.state.started == [1, 2] && clock.pendingSleepCount == 1 })
        clock.advance(by: .seconds(1))

        #expect(await waitUntil { store.state.finished == [2] })
        #expect(store.state.cancelled.isEmpty)
    }

    @Test("작업을 취소하면 결과가 반영되지 않고 취소는 실패로 바뀌지 않는다")
    func cancelStopsTask() async {
        let clock = ManualClock()
        let store = LoadingStore(clock: clock)

        store.send(.load(1))
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        store.send(.stop)

        #expect(await waitUntil { clock.pendingSleepCount == 0 })
        clock.advance(by: .seconds(1))
        store.send(.load(2))
        #expect(await waitUntil { store.state.started == [1, 2] })
        #expect(store.state.finished.isEmpty)
        #expect(store.state.cancelled.isEmpty)
    }

    @Test("Store가 해제되면 Store가 시작한 작업을 취소한다")
    func deinitCancelsTasks() async {
        let clock = ManualClock()
        var store: LoadingStore? = LoadingStore(clock: clock)
        weak let released = store

        store?.send(.load(1))
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        store = nil

        #expect(released == nil)
        #expect(await waitUntil { clock.pendingSleepCount == 0 })
    }
}

private enum LoadingIntent: Sendable {
    case load(Int)
    case refresh(Int)
    case stop
}

private enum LoadingEvent: Sendable {
    case started(Int)
    case finished(Int)
    case cancelled(Int)
}

private struct LoadingState {
    var started: [Int] = []
    var finished: [Int] = []
    var cancelled: [Int] = []
}

private final class LoadingStore: MviStore<LoadingIntent, LoadingEvent, LoadingState, Never> {
    private enum Work {
        case load
    }

    private let clock: ManualClock

    init(clock: ManualClock) {
        self.clock = clock
        super.init(initialState: LoadingState())
    }

    override func handle(_ intent: LoadingIntent) async {
        switch intent {
        case .load(let id):
            launch(Work.load, policy: .singleFlight) { [clock] output throws(CancellationError) in
                await output.send(.started(id))
                try await clock.sleep(for: .seconds(1))
                await output.send(.finished(id))
            }
        case .refresh(let id):
            launch(Work.load, policy: .restart) { [clock] output throws(CancellationError) in
                await output.send(.started(id))
                do throws(CancellationError) {
                    try await clock.sleep(for: .seconds(1))
                } catch {
                    // 취소된 작업이 보내는 결과는 Store에 닿지 않아야 합니다.
                    await output.send(.cancelled(id))
                    throw error
                }
                await output.send(.finished(id))
            }
        case .stop:
            cancel(Work.load)
        }
    }

    override nonisolated static func reduce(_ state: LoadingState, _ event: LoadingEvent) -> LoadingState {
        var next = state
        switch event {
        case .started(let id): next.started.append(id)
        case .finished(let id): next.finished.append(id)
        case .cancelled(let id): next.cancelled.append(id)
        }
        return next
    }
}
