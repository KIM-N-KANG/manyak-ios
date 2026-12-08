import ManyakCommon
import ManyakTesting
import Synchronization
import Testing

@testable import ManyakMy

final class FakeWithdrawal: WithdrawalRequesting {
    let results = AsyncGate<DomainResult<Void>>()
    private let count = Mutex(0)
    var requestCount: Int { count.withLock { $0 } }

    func withdraw() async throws(CancellationError) -> DomainResult<Void> {
        count.withLock { $0 += 1 }
        return await results.wait()
    }
}

@MainActor
@Suite("회원 탈퇴 Store")
struct WithdrawalStoreTests {
    private let api = FakeWithdrawal()
    private let analytics = AnalyticsLog()

    private func makeStore(
        endSession: @escaping @MainActor @Sendable () -> Void = {}
    ) -> (
        WithdrawalStore, CollectedEffects<WithdrawalEffect>
    ) {
        let store = WithdrawalStore(requests: api, analytics: analytics, endSession: endSession)
        let effects = CollectedEffects(store.effects())
        store.send(.appeared)
        return (store, effects)
    }

    @Test("네 항목을 모두 확인하기 전에는 요청하지 않고 마지막 체크 직후의 제출은 받는다")
    func requiresAllConfirmations() async {
        let (store, _) = makeStore()
        for item in WithdrawalConfirmation.allCases.dropLast() {
            store.send(.toggle(item))
        }
        store.send(.submit)
        store.send(.toggle(.socialLogin))
        store.send(.submit)

        #expect(await waitUntil { api.results.waitingCount == 1 && store.state.isSubmitting })
        #expect(api.requestCount == 1)
    }

    @Test("서버가 탈퇴를 확인하면 완료를 기록하고 세션 종료를 시작하며 잠금을 풀지 않는다")
    func endsSessionAfterServerSuccess() async {
        let ended = Counter()
        let (store, _) = makeStore(endSession: { ended.increment() })
        for item in WithdrawalConfirmation.allCases {
            store.send(.toggle(item))
        }
        store.send(.submit)
        #expect(await waitUntil { api.results.waitingCount == 1 })
        #expect(ended.value == 0)

        api.results.finish(.success(()))

        #expect(await waitUntil { ended.value == 1 })
        #expect(store.state.isSubmitting)
        #expect(analytics.names == ["client_withdrawal_viewed", "client_withdrawal_completed"])
    }

    @Test("실패하면 체크를 둔 채 잠금을 풀고 알리며 세션을 끝내지 않는다")
    func failureKeepsChecks() async {
        let ended = Counter()
        let (store, effects) = makeStore(endSession: { ended.increment() })
        for item in WithdrawalConfirmation.allCases {
            store.send(.toggle(item))
        }
        store.send(.submit)
        #expect(await waitUntil { api.results.waitingCount == 1 })
        api.results.finish(.failure(.network))

        #expect(await waitUntil { effects.received == [.failed] && !store.state.isSubmitting })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.checked.count == WithdrawalConfirmation.allCases.count)
        #expect(ended.value == 0)
    }

    @Test("제출 중에는 체크를 바꾸지 않는다")
    func submittingLocksChecks() {
        var state = WithdrawalState()
        state.isSubmitting = true
        #expect(WithdrawalStore.reduce(state, .toggled(.credit)) == state)
    }
}

/// 메인 액터에서 부른 횟수입니다.
@MainActor
final class Counter {
    private(set) var value = 0

    func increment() {
        value += 1
    }
}
