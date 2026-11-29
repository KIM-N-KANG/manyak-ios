import ManyakAnalytics
import ManyakAuth
import ManyakCommon
import Synchronization

@testable import ManyakLogin

/// 테스트가 결과를 넣어 줄 때까지 로그인을 붙잡아 두는 대역입니다. 받은 제공자를 기록합니다.
final class ControlledSignIn: SocialSigningIn {
    private struct Box {
        var providers: [AuthProvider] = []
        var waiters: [CheckedContinuation<DomainResult<SignInOutcome>, Never>] = []
    }

    private let box = Mutex(Box())

    var providers: [AuthProvider] {
        box.withLock { $0.providers }
    }

    var waitingCount: Int {
        box.withLock { $0.waiters.count }
    }

    func signIn(with provider: AuthProvider) async throws(CancellationError) -> DomainResult<SignInOutcome> {
        await withCheckedContinuation { continuation in
            box.withLock { box in
                box.providers.append(provider)
                box.waiters.append(continuation)
            }
        }
    }

    /// 가장 먼저 기다린 로그인을 `result`로 끝냅니다.
    func finish(_ result: DomainResult<SignInOutcome>) {
        let waiter = box.withLock { $0.waiters.isEmpty ? nil : $0.waiters.removeFirst() }
        waiter?.resume(returning: result)
    }
}

/// 테스트가 세션 상태를 직접 보내는 흐름입니다.
final class SessionFeed: Sendable {
    let states: AsyncStream<SessionState>
    private let continuation: AsyncStream<SessionState>.Continuation

    init(_ initial: SessionState) {
        (states, continuation) = AsyncStream.makeStream(of: SessionState.self)
        continuation.yield(initial)
    }

    func send(_ state: SessionState) {
        continuation.yield(state)
    }
}

final class AnalyticsLog: AnalyticsTracking {
    private let tracked = Mutex<[AnalyticsEvent]>([])

    var events: [AnalyticsEvent] {
        tracked.withLock { $0 }
    }

    func track(_ event: AnalyticsEvent) {
        tracked.withLock { $0.append(event) }
    }
}
