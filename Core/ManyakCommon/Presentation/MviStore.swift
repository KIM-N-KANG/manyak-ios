import Observation

/// 화면 Store의 공통 기반입니다.
///
/// 흐름은 `send(_:)` → `handle(_:)`의 부수효과 → `dispatch(_:)` → `reduce(_:_:)` → `state`입니다.
/// Intent와 Event는 각각 `unbounded` 통로 하나와 소비자 하나로 도착 순서대로 처리하고,
/// `state`는 Event 소비자만 `reduce` 결과로 씁니다.
/// 화면은 `effects()`를 `.task` 하나에서만 수집합니다.
@MainActor
@Observable
open class MviStore<Intent: Sendable, Event: Sendable, State, Effect: Sendable> {
    public private(set) var state: State

    @ObservationIgnored private let intents: AsyncStream<Intent>.Continuation
    @ObservationIgnored private let events: AsyncStream<MviEventMessage<Event>>.Continuation
    @ObservationIgnored private let effectQueue = EffectQueue<Effect>()
    @ObservationIgnored private var tasks: [AnyHashable: (token: UInt64, task: Task<Void, Never>)] = [:]
    @ObservationIgnored private var lastTaskToken: UInt64 = 0

    public init(initialState: State) {
        state = initialState
        let (intentStream, intents) = AsyncStream.makeStream(of: Intent.self, bufferingPolicy: .unbounded)
        let (eventStream, events) = AsyncStream.makeStream(of: MviEventMessage<Event>.self, bufferingPolicy: .unbounded)
        self.intents = intents
        self.events = events
        // 소비 루프가 Store를 강하게 잡으면 화면이 사라져도 Store가 해제되지 않습니다.
        Task { [weak self] in
            for await intent in intentStream {
                guard let self else { return }
                await self.handle(intent)
            }
        }
        Task { [weak self] in
            for await message in eventStream {
                switch message {
                case .event(let event):
                    guard let self else { return }
                    self.state = Self.reduce(self.state, event)
                case .reduced(let waiter):
                    waiter.resume()
                }
            }
        }
    }

    // 화면이 계층에서 빠져 Store가 해제되면 Store가 시작한 작업도 끝냅니다.
    // Task는 핸들이 사라져도 저절로 취소되지 않습니다.
    isolated deinit {
        intents.finish()
        events.finish()
        effectQueue.finish()
        for running in tasks.values {
            running.task.cancel()
        }
    }

    /// 화면이 부르는 유일한 입력입니다.
    public final func send(_ intent: Intent) {
        Self.enqueue(intent, into: intents)
    }

    /// 수집을 시작할 때마다 새 스트림을 돌려주고 이전 수집 스트림은 끝냅니다.
    /// 수집이 없는 동안의 Effect는 보관했다가 다음 수집에서 순서대로 한 번 전달합니다.
    public final func effects() -> AsyncStream<Effect> {
        effectQueue.makeStream()
    }

    /// 수집이 다음 Effect를 기다리는 중인지입니다. 테스트가 취소 경쟁을 재현할 때만 씁니다.
    var isWaitingForEffect: Bool {
        effectQueue.hasWaiter
    }

    /// 시작한 작업이 남아 있는지입니다. 작업 키는 작업이 끝 Event를 보낸 뒤 돌아와야 풀리므로
    /// 테스트가 같은 키의 작업을 다시 시작하거나 일어나지 않아야 할 호출을 확인하기 전에 기다릴 때만 씁니다.
    var hasRunningTasks: Bool {
        !tasks.isEmpty
    }

    /// 남은 작업 수입니다. 화면이 보이는 동안 계속 도는 관찰 작업이 있는 Store의 테스트가 그 밖의 작업이 끝나기를
    /// 기다릴 때 씁니다.
    var runningTaskCount: Int {
        tasks.count
    }

    /// Intent를 하나씩 처리합니다. 오래 걸리는 작업은 기다리지 말고 `launch`로 시작합니다.
    ///
    /// 앞 Intent가 보낸 Event가 아직 `reduce`되지 않은 `state`를 볼 수 있으므로
    /// 중복 실행은 `state`가 아니라 `launch`의 작업 키와 `.singleFlight`로 막습니다.
    /// 서로 겹치면 안 되는 다른 작업은 `isRunning(_:)`으로 막고, 취소할 작업도 `state`가 아니라 작업 키로 정합니다.
    /// 보낼 값이나 그 요청을 막는 잠금을 `state`로 정해야 하면 먼저 `awaitDispatchedEvents()`를 기다립니다.
    open func handle(_ intent: Intent) async {
        preconditionFailure("\(Self.self)가 handle(_:)을 구현하지 않았습니다.")
    }

    /// 순수 함수입니다. 부수효과, 관측 호출과 Store 상태 읽기를 하지 않습니다.
    open nonisolated class func reduce(_ state: State, _ event: Event) -> State {
        preconditionFailure("\(Self.self)가 reduce(_:_:)를 구현하지 않았습니다.")
    }

    public final func dispatch(_ event: Event) {
        Self.enqueue(.event(event), into: events)
    }

    /// 지금까지 통로에 넣은 Event가 모두 `state`에 반영될 때까지 기다립니다.
    ///
    /// Intent 처리는 앞 Intent가 보낸 Event가 반영되기 전 `state`를 볼 수 있습니다. 부수효과의 내용(보낼 값)이나
    /// 그 부수효과를 막는 잠금을 `state`로 정해야 하면 먼저 이것을 기다립니다. 기다리는 동안 다음 Intent는 처리하지 않습니다.
    /// 그 사이 시작한 작업이 보내는 Event는 기다리지 않습니다.
    public final func awaitDispatchedEvents() async {
        await withCheckedContinuation { waiter in
            Self.enqueue(.reduced(waiter), into: events)
        }
    }

    public final func emit(_ effect: Effect) {
        effectQueue.push(effect)
    }

    /// 작업 종류마다 핸들을 하나 보관하는 작업을 시작합니다.
    ///
    /// 작업은 Store 대신 `output`으로 결과를 보내므로 Store의 해제를 막지 않습니다.
    /// 작업은 취소만 던집니다. 취소는 실패로 바꾸지 않고, 그 밖의 실패는 `DomainResult`로 받아 Event로 보냅니다.
    /// Swift는 클로저의 오류 타입을 추론하지 않으므로 클로저에 `output throws(CancellationError) in`을 적습니다.
    /// `.singleFlight`로 무시했으면 `false`입니다.
    @discardableResult
    public final func launch<Key: Hashable & Sendable>(
        _ key: Key,
        policy: LaunchPolicy = .singleFlight,
        operation: @escaping @Sendable (MviOutput<Event, Effect>) async throws(CancellationError) -> Void
    ) -> Bool {
        if let running = tasks[AnyHashable(key)] {
            switch policy {
            case .singleFlight:
                return false
            case .restart:
                running.task.cancel()
            }
        }
        lastTaskToken &+= 1
        let token = lastTaskToken
        let output = MviOutput(events: events, effectQueue: effectQueue)
        let task = Task { [weak self] in
            try? await operation(output)
            self?.finishTask(key, token: token)
        }
        tasks[AnyHashable(key)] = (token, task)
        return true
    }

    /// `key` 종류의 작업을 보관 중인지입니다.
    ///
    /// 서로 겹치면 안 되는 다른 종류의 작업을 시작하기 전에 확인합니다.
    /// `state`는 앞 Intent가 보낸 Event가 반영되기 전일 수 있어 이 확인을 대신하지 못합니다.
    /// `awaitDispatchedEvents()`를 기다려도 작업이 보내는 시작과 끝 Event는 아직 반영되지 않았을 수 있습니다.
    /// `cancel(_:)`은 키를 바로 지우므로 취소한 작업이 아직 끝나지 않았어도 `false`입니다.
    public final func isRunning<Key: Hashable & Sendable>(_ key: Key) -> Bool {
        tasks[AnyHashable(key)] != nil
    }

    /// 보관한 작업을 취소합니다. 취소된 작업의 늦은 결과는 Store에 닿지 않습니다.
    public final func cancel<Key: Hashable & Sendable>(_ key: Key) {
        tasks.removeValue(forKey: AnyHashable(key))?.task.cancel()
    }

    private func finishTask<Key: Hashable & Sendable>(_ key: Key, token: UInt64) {
        if tasks[AnyHashable(key)]?.token == token {
            tasks[AnyHashable(key)] = nil
        }
    }

    private static func enqueue<Element: Sendable>(
        _ element: Element,
        into continuation: AsyncStream<Element>.Continuation
    ) {
        // 통로는 deinit에서만 닫히므로 Store가 살아 있는 동안 넣은 값은 항상 대기열에 들어갑니다.
        guard case .enqueued = continuation.yield(element) else {
            assertionFailure("닫힌 통로에 값을 넣었습니다.")
            return
        }
    }
}

public enum LaunchPolicy: Sendable {
    /// 같은 종류의 작업이 실행 중이면 새 요청을 무시합니다.
    case singleFlight
    /// 같은 종류의 이전 작업을 취소하고 새로 시작합니다.
    case restart
}

/// `MviStore.launch`로 시작한 작업이 Event와 Effect를 보내는 통로입니다.
///
/// 취소 여부를 보내는 작업의 `Task.isCancelled`로 판단하므로 `launch` 작업과 그 구조화된 하위 작업에서만 씁니다.
/// 구조화되지 않은 `Task`에 넘기면 Store가 작업을 취소해도 결과가 닿습니다.
public struct MviOutput<Event: Sendable, Effect: Sendable>: Sendable {
    fileprivate let events: AsyncStream<MviEventMessage<Event>>.Continuation
    fileprivate let effectQueue: EffectQueue<Effect>

    /// 취소 확인과 전달이 Store와 같은 메인 액터에서 일어나므로 취소 뒤의 결과는 Store에 닿지 않습니다.
    @MainActor
    public func send(_ event: Event) {
        guard !Task.isCancelled else { return }
        // Store가 이미 해제돼 통로가 닫혔으면 결과를 받을 화면도 없습니다.
        _ = events.yield(.event(event))
    }

    @MainActor
    public func emit(_ effect: Effect) {
        guard !Task.isCancelled else { return }
        effectQueue.push(effect)
    }
}

/// Event 통로의 값입니다. 기다림 표시는 그 앞에 넣은 Event가 모두 반영된 뒤에 풀립니다.
private enum MviEventMessage<Event: Sendable>: Sendable {
    case event(Event)
    case reduced(CheckedContinuation<Void, Never>)
}
