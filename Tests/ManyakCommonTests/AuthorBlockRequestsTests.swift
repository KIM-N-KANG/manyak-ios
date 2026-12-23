import ManyakTesting
import Testing

@testable import ManyakCommon

@MainActor
@Suite("작성자 차단 요청의 수명")
struct AuthorBlockRequestsTests {
    private let changes = AuthorBlockChanges()
    private let calls = PendingCalls<Void>()

    /// 신호를 받았는지입니다.
    private final class Signals {
        var received = false
    }

    private func observed() -> Signals {
        let signals = Signals()
        let stream = changes.changes()
        Task {
            for await _ in stream { signals.received = true }
        }
        return signals
    }

    @Test("부른 화면이 사라져 작업이 취소돼도 요청을 끝까지 보내고 목록에 알린다")
    func survivesCaller() async {
        let requests = AuthorBlockRequests(changes: changes)
        let signals = observed()
        let caller = Task { [calls] in
            _ = try? await requests.run { () async throws(CancellationError) in try await calls.call() }
        }
        #expect(await waitUntil { calls.waitingCount == 1 })
        caller.cancel()
        calls.resolve(.success(()))
        #expect(await waitUntil { signals.received })
    }

    @Test("세션 종료로 취소한 요청은 취소로 끝나고 목록에 알리지 않는다")
    func cancelAll() async {
        let requests = AuthorBlockRequests(changes: changes)
        let signals = observed()
        let caller = Task { [calls] in
            do {
                _ = try await requests.run { () async throws(CancellationError) in try await calls.call() }
                return false
            } catch {
                return true
            }
        }
        #expect(await waitUntil { calls.waitingCount == 1 })
        requests.cancelAll()
        #expect(await caller.value)
        #expect(!signals.received)
    }
}
