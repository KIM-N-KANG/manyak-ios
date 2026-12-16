import ManyakCommon
import Synchronization

/// 인증 작업 하나가 시작할 때 받은 세션 세대입니다. 결과를 반영할 때 `SessionGate`에 다시 냅니다.
public struct SessionWork: Sendable, Equatable {
    public let generation: UInt64
}

/// 세션을 끝내야 한다는 판정입니다. `generation`은 판정한 세션의 세대입니다.
public struct SessionTerminationRequest: Sendable, Equatable {
    public let notice: SessionEndNotice
    public let generation: UInt64
}

/// 세션 세대, 종료 장벽과 공개 세션 상태를 한 액터 격리 안에서 다룹니다.
///
/// 인증 작업과 회원 데이터 쓰기는 `begin()`으로 세대를 받고 결과를 `commit(_:_:)` 안에서 씁니다.
/// 종료가 장벽을 닫으면 세대가 오르므로 그 전에 시작한 작업의 늦은 결과는 버려집니다. 취소만으로는 늦은 결과를 막지 못합니다.
public actor SessionGate {
    public private(set) var state: SessionState = .pending
    /// 재발급 거절과 토큰 손상처럼 세션을 끝내야 하는 판정입니다. 앱 타깃의 종료 조정자 하나가 읽습니다.
    ///
    /// 보내는 쪽은 종료를 기다리지 않습니다. 종료는 장벽을 닫고 인증 작업이 끝나기를 기다리므로
    /// 인증 작업 안에서 종료를 기다리면 서로를 기다리게 됩니다.
    /// 세대마다 한 번만 보냅니다. 읽는 쪽은 `isPending(_:)`으로 이미 끝난 세션의 요청을 거릅니다.
    public nonisolated let terminationRequests: AsyncStream<SessionTerminationRequest>

    private let terminationContinuation: AsyncStream<SessionTerminationRequest>.Continuation
    private let clock: any AppClock
    private var generation: UInt64 = 0
    private var isClosed = false
    /// 종료를 요청한 세대입니다. 그 세대에서는 새 작업을 시작하거나 결과를 반영하지 않습니다.
    private var endingGeneration: UInt64?
    private var works: [UInt64: RegisteredWork] = [:]
    private var observers: [UInt64: AsyncStream<SessionState>.Continuation] = [:]
    private var lastID: UInt64 = 0

    /// 장벽을 닫은 뒤 등록된 작업이 끝나기를 기다리는 한도입니다. 취소에 응하지 않는 작업이 종료를 막지 않게 합니다.
    static let workJoinTimeout: Duration = .seconds(3)

    public init(clock: any AppClock) {
        self.clock = clock
        (terminationRequests, terminationContinuation) = AsyncStream.makeStream(of: SessionTerminationRequest.self)
    }

    deinit {
        terminationContinuation.finish()
        for observer in observers.values {
            observer.finish()
        }
    }

    /// 지금 세대로 인증 작업을 시작합니다. 장벽이 닫혀 있거나 종료를 요청한 세대이면 `nil`이며 작업을 시작하지 않습니다.
    public func begin() -> SessionWork? {
        let work = SessionWork(generation: generation)
        return isCurrent(work) ? work : nil
    }

    /// `work`의 세대가 아직 현재이면 `body`를 이 액터 격리 안에서 실행합니다. 아니면 실행하지 않고 `nil`입니다.
    ///
    /// `body`는 동기 함수라 확인과 쓰기 사이에 다른 작업이 끼어들지 않습니다. 결과 반영만 하고 요청은 밖에서 보냅니다.
    public func commit<T: Sendable>(_ work: SessionWork, _ body: @Sendable () -> T) -> T? {
        isCurrent(work) ? body() : nil
    }

    /// `commit(_:_:)`과 같고 `body`가 공개 상태를 바꿀 수 있습니다. 토큰 저장과 회원 공개를 한 격리 안에서 할 때 씁니다.
    func commitIsolated<T: Sendable>(_ work: SessionWork, _ body: @Sendable (isolated SessionGate) -> T) -> T? {
        isCurrent(work) ? body(self) : nil
    }

    /// `work`의 세대에 묶인 작업을 등록하고 시작합니다. 장벽이 닫히면 취소됩니다.
    /// 세대가 이미 바뀌었으면 시작하지 않고 `nil`입니다. 작업은 호출자의 취소와 관계없이 돕니다.
    public func start<T: Sendable>(
        _ work: SessionWork,
        _ operation: @escaping @Sendable () async -> T
    ) -> Task<T, Never>? {
        guard isCurrent(work) else { return nil }
        let id = nextID()
        let task = Task {
            let value = await operation()
            self.finish(id)
            return value
        }
        works[id] = RegisteredWork(cancel: { task.cancel() }, join: { _ = await task.value })
        return task
    }

    /// 세션을 끝내야 한다고 알립니다. `work`의 세대가 이미 끝났거나 이미 요청했으면 알리지 않습니다.
    /// 요청한 뒤로 그 세대의 작업은 시작하지도 반영하지도 않습니다. 거절된 refresh 토큰으로 다시 재발급하지 않게 합니다.
    public func requestTermination(_ notice: SessionEndNotice, for work: SessionWork) {
        guard isCurrent(work) else { return }
        endingGeneration = work.generation
        terminationContinuation.yield(SessionTerminationRequest(notice: notice, generation: work.generation))
    }

    /// 요청한 세션이 아직 끝나지 않았는지입니다. 장벽을 닫은 뒤 늦게 읽은 요청이 다음 회원을 끝내지 않게 합니다.
    public func isPending(_ request: SessionTerminationRequest) -> Bool {
        !isClosed && request.generation == generation
    }

    /// 종료 저널에 남기는 지금 세대입니다.
    var currentGeneration: UInt64 {
        generation
    }

    /// 지금 상태부터 바뀔 때마다 받는 흐름입니다. 세션 전환을 놓치지 않도록 중간 상태도 버리지 않습니다.
    public func states() -> AsyncStream<SessionState> {
        let (stream, continuation) = AsyncStream.makeStream(of: SessionState.self)
        let id = nextID()
        observers[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.removeObserver(id) }
        }
        continuation.yield(state)
        return stream
    }

    /// 종료 장벽을 닫습니다. 세대를 올리고 `pending`을 공개한 뒤 등록된 작업을 취소하고 끝나기를 기다립니다.
    public func closeBarrier() async {
        isClosed = true
        generation &+= 1
        publish(.pending)
        let running = Array(works.values)
        for work in running {
            work.cancel()
        }
        await Self.join(running, timeout: Self.workJoinTimeout, clock: clock)
    }

    /// 종료 정리가 끝났습니다. 장벽을 열고 게스트를 공개합니다. 세대는 되돌리지 않습니다.
    public func reopen(notice: SessionEndNotice?) {
        isClosed = false
        publish(.guest(notice: notice))
    }

    /// 종료 정리가 재시도를 다 쓰고도 끝나지 않았습니다. 루트는 메인 화면 대신 재시도 화면을 보입니다. 장벽 상태는 바꾸지 않습니다.
    public func failCleanup() {
        publish(.cleanupFailed)
    }

    /// 세션이 끝난 이유를 사용자가 봤습니다. 안내만 지우고 게스트는 그대로 둡니다. 게스트가 아니면 아무것도 바꾸지 않습니다.
    ///
    /// 지우지 않으면 나중에 다른 일로 연 로그인 화면이 지난 안내를 다시 보입니다.
    public func acknowledgeNotice() {
        guard case .guest(.some) = state else { return }
        publish(.guest(notice: nil))
    }

    func publish(_ newState: SessionState) {
        guard newState != state else { return }
        state = newState
        for observer in observers.values {
            observer.yield(newState)
        }
    }

    private func isCurrent(_ work: SessionWork) -> Bool {
        !isClosed && work.generation == generation && endingGeneration != generation
    }

    private func nextID() -> UInt64 {
        lastID &+= 1
        return lastID
    }

    private func finish(_ id: UInt64) {
        works[id] = nil
    }

    private func removeObserver(_ id: UInt64) {
        observers[id] = nil
    }

    /// 작업이 모두 끝나거나 한도가 지나면 돌아옵니다. `Task.value`는 기다리는 쪽을 취소해도 돌아오지 않아 직접 경주시킵니다.
    private static func join(_ works: [RegisteredWork], timeout: Duration, clock: any AppClock) async {
        guard !works.isEmpty else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let once = ResumeOnce(continuation)
            let timer = Task {
                try? await clock.sleep(for: timeout)
                once.resume()
            }
            Task {
                for work in works {
                    await work.join()
                }
                timer.cancel()
                once.resume()
            }
        }
    }
}

private struct RegisteredWork: Sendable {
    let cancel: @Sendable () -> Void
    let join: @Sendable () async -> Void
}

private final class ResumeOnce: Sendable {
    private let continuation: Mutex<CheckedContinuation<Void, Never>?>

    init(_ continuation: CheckedContinuation<Void, Never>) {
        self.continuation = Mutex(continuation)
    }

    func resume() {
        continuation.withLock { pending in
            pending?.resume()
            pending = nil
        }
    }
}
