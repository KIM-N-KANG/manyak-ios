import ManyakTesting
import Testing

@testable import ManyakCommon

@MainActor
@Suite("MviStore 통로 계약")
struct MviStoreContractTests {
    @Test("여러 작업이 동시에 보낸 Event도 한 소비자가 보낸 순서대로 reduce한다")
    func preservesOrder() async {
        let store = RecordingStore()

        store.send(.fanOut(workers: 8, eventsEach: 200))

        #expect(await waitUntil { store.state.recorded.count == 1_600 })
        for worker in 0..<8 {
            let values = store.state.recorded.filter { $0.worker == worker }.map(\.value)
            #expect(values == Array(0..<200))
        }
    }

    @Test("소비 전에 Intent와 Event를 대량으로 보내도 버리지 않는다")
    func keepsEverythingWhenSaturated() async {
        let store = RecordingStore()

        for value in 0..<10_000 {
            store.send(.record(value))
        }

        #expect(await waitUntil { store.state.recorded.count == 10_000 })
        #expect(store.state.recorded.map(\.value) == Array(0..<10_000))
    }

    @Test("Store가 시작한 여러 작업의 결과가 동시에 와도 덮어써 잃지 않는다")
    func reducerIsTheSingleWriter() async {
        let store = RecordingStore()

        store.send(.fanOut(workers: 200, eventsEach: 1))

        #expect(await waitUntil { store.state.recorded.count == 200 })
        #expect(Set(store.state.recorded.map(\.worker)) == Set(0..<200))
    }

    @Test("보낸 Event의 반영을 기다리면 같은 처리 안에서 보낸 Event도 반영된 state를 본다")
    func awaitDispatchedEventsSeesOwnEvents() async {
        let store = RecordingStore()
        let collector = EffectCollector(store.effects())

        // 처리 안에서 보낸 Event는 그 처리가 중단되기 전까지 반영되지 않으므로 기다리지 않으면 결정적으로 0을 봅니다.
        store.send(.recordThenCount(3))

        #expect(await waitUntil { collector.received == ["3"] })
    }

    @Test("앞 Intent가 보낸 Event의 반영을 기다린 뒤에는 그 Event가 모두 반영된 state를 본다")
    func awaitDispatchedEventsSeesEarlierEvents() async {
        let store = RecordingStore()
        let collector = EffectCollector(store.effects())

        for round in 1...20 {
            for value in 0..<100 {
                store.send(.record(value))
            }
            store.send(.countAfterDispatched)
            #expect(await waitUntil { collector.received.count == round })
        }

        #expect(collector.received == (1...20).map { "\($0 * 100)" })
    }

    @Test("이미 받은 Effect는 다시 수집해도 오지 않는다")
    func doesNotReplayOnRecollection() async {
        let store = RecordingStore()
        let first = EffectCollector(store.effects())
        store.send(.notify("first"))
        #expect(await waitUntil { first.received == ["first"] })
        first.stop()

        let second = EffectCollector(store.effects())
        store.send(.notify("second"))

        #expect(await waitUntil { second.received == ["second"] })
        #expect(first.received == ["first"])
    }

    @Test("꺼내기 전에 수집이 취소된 Effect는 다음 수집에서 순서대로 한 번 받는다")
    func returnsUntakenEffectsWhenCollectionIsCancelled() async {
        let store = RecordingStore()
        store.emit("a")
        store.emit("b")
        store.emit("c")
        let slow = EffectCollector(store.effects(), pausesAfterEach: true)
        #expect(await waitUntil { slow.received == ["a"] })
        slow.stop()

        let next = EffectCollector(store.effects())
        store.emit("d")

        #expect(await waitUntil { next.received == ["b", "c", "d"] })
        #expect(slow.received == ["a"])
    }

    @Test("기다리던 수집에 Effect가 넘어간 직후 취소돼도 그 Effect는 다음 수집이 받는다")
    func returnsEffectHandedToCancelledCollection() async {
        let store = RecordingStore()
        let cancelled = EffectCollector(store.effects())
        #expect(await waitUntil { store.isWaitingForEffect })

        cancelled.stop()
        store.emit("late")

        let next = EffectCollector(store.effects())
        #expect(await waitUntil { next.received == ["late"] })
        #expect(cancelled.received.isEmpty)
    }

    @Test("넘겨받은 Effect를 이전 수집이 받기 전에 새 수집이 시작돼도 다음 수집은 낸 순서대로 받는다")
    func keepsOrderWhenNewCollectionStartsBeforeHandedEffectArrives() async {
        // 취소된 이전 수집이 깨어나는 시점과 새 수집이 처음 꺼내는 시점의 순서는 실행마다 달라 여러 번 반복합니다.
        for _ in 0..<200 {
            let store = RecordingStore()
            let cancelled = EffectCollector(store.effects())
            #expect(await waitUntil { store.isWaitingForEffect })

            cancelled.stop()
            store.emit("a")
            store.emit("b")
            let next = EffectCollector(store.effects())

            let receivedBoth = await waitUntil { next.received.count == 2 }
            #expect(receivedBoth)
            #expect(next.received == ["a", "b"])
            // 늦게 깨어난 이전 수집이 넘겨받았던 Effect를 받지 않고 끝나는지까지 봅니다.
            #expect(await waitUntil { cancelled.isFinished })
            #expect(cancelled.received.isEmpty)
            // 유실이 생기면 반복마다 대기 제한을 다 쓰므로 첫 실패에서 멈춥니다.
            guard receivedBoth, next.received == ["a", "b"], cancelled.received.isEmpty else { break }
        }
    }

    @Test("수집이 없는 동안 낸 Effect는 보관했다가 다음 수집에서 순서대로 한 번 받는다")
    func keepsEffectsWhileNotCollecting() async {
        let store = RecordingStore()
        store.emit("before any collection")
        let first = EffectCollector(store.effects())
        #expect(await waitUntil { first.received == ["before any collection"] })
        first.stop()

        store.emit("a")
        store.emit("b")
        let second = EffectCollector(store.effects())

        #expect(await waitUntil { second.received == ["a", "b"] })
        store.emit("c")
        #expect(await waitUntil { second.received == ["a", "b", "c"] })
        #expect(first.received == ["before any collection"])
    }

    @Test("새 수집을 시작하면 이전 수집 스트림은 끝난다")
    func newCollectionEndsThePreviousOne() async {
        let store = RecordingStore()
        let previous = EffectCollector(store.effects())

        let current = EffectCollector(store.effects())
        store.emit("only current")

        #expect(await waitUntil { previous.isFinished })
        #expect(await waitUntil { current.received == ["only current"] })
        #expect(previous.received.isEmpty)
    }
}

private struct Recorded: Equatable {
    let worker: Int
    let value: Int
}

private enum RecordingIntent: Sendable {
    case record(Int)
    case notify(String)
    case fanOut(workers: Int, eventsEach: Int)
    /// 앞서 보낸 Event의 반영을 기다린 뒤 기록 수를 Effect로 냅니다.
    case countAfterDispatched
    /// 같은 처리 안에서 Event를 보내고 반영을 기다린 뒤 기록 수를 냅니다. 기다리지 않으면 늘 0입니다.
    case recordThenCount(Int)
}

private enum RecordingEvent: Sendable {
    case recorded(worker: Int, value: Int)
}

private struct RecordingState {
    var recorded: [Recorded] = []
}

private final class RecordingStore: MviStore<RecordingIntent, RecordingEvent, RecordingState, String> {
    init() {
        super.init(initialState: RecordingState())
    }

    override func handle(_ intent: RecordingIntent) async {
        switch intent {
        case .record(let value):
            dispatch(.recorded(worker: 0, value: value))
        case .notify(let message):
            emit(message)
        case .countAfterDispatched:
            await awaitDispatchedEvents()
            emit("\(state.recorded.count)")
        case .recordThenCount(let count):
            for value in 0..<count {
                dispatch(.recorded(worker: 0, value: value))
            }
            await awaitDispatchedEvents()
            emit("\(state.recorded.count)")
        case .fanOut(let workers, let eventsEach):
            for worker in 0..<workers {
                launch(worker) { output throws(CancellationError) in
                    for value in 0..<eventsEach {
                        await output.send(.recorded(worker: worker, value: value))
                    }
                }
            }
        }
    }

    override nonisolated static func reduce(_ state: RecordingState, _ event: RecordingEvent) -> RecordingState {
        var next = state
        switch event {
        case .recorded(let worker, let value):
            next.recorded.append(Recorded(worker: worker, value: value))
        }
        return next
    }
}

/// 화면의 `.task` 하나처럼 Effect를 수집합니다. `stop()`은 화면이 사라져 `.task`가 취소되는 것과 같습니다.
@MainActor
private final class EffectCollector {
    private(set) var received: [String] = []
    private(set) var isFinished = false
    private var task: Task<Void, Never>?

    init(_ effects: AsyncStream<String>, pausesAfterEach: Bool = false) {
        task = Task { [weak self] in
            for await effect in effects {
                self?.received.append(effect)
                if pausesAfterEach {
                    try? await Task.sleep(for: .seconds(60))
                }
            }
            self?.isFinished = true
        }
    }

    func stop() {
        task?.cancel()
    }
}
