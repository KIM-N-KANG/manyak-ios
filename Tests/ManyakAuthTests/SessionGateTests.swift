import ManyakTesting
import Synchronization
import Testing

@testable import ManyakAuth

@Suite("세션 세대와 종료 장벽")
struct SessionGateTests {
    @Test("장벽이 닫힌 뒤에는 이전 세대의 결과를 반영하지 않고 다시 열어도 반영하지 않는다")
    func rejectsStaleWork() async throws {
        let gate = SessionGate(clock: ManualClock())
        let old = try #require(await gate.begin())

        await gate.closeBarrier()
        #expect(await gate.begin() == nil)
        #expect(await gate.commit(old) { true } == nil)

        await gate.reopen(notice: nil)
        #expect(await gate.commit(old) { true } == nil)
        let next = try #require(await gate.begin())
        #expect(await gate.commit(next) { true } == true)
    }

    @Test("상태 흐름은 지금 상태부터 모든 전환을 순서대로 보낸다")
    func publishesEveryTransition() async throws {
        let gate = SessionGate(clock: ManualClock())
        var states = await gate.states().makeAsyncIterator()
        let work = try #require(await gate.begin())

        _ = await gate.commitIsolated(work) { gate in gate.publish(.member) }
        await gate.closeBarrier()
        await gate.failCleanup()
        await gate.reopen(notice: .accountSuspended)

        #expect(await states.next() == .pending)
        #expect(await states.next() == .member)
        #expect(await states.next() == .pending)
        #expect(await states.next() == .cleanupFailed)
        #expect(await states.next() == .guest(notice: .accountSuspended))
    }

    @Test("본 안내를 지우면 안내 없는 게스트를 한 번만 공개하고 세대는 그대로다")
    func acknowledgesNotice() async throws {
        let gate = SessionGate(clock: ManualClock())
        await gate.reopen(notice: .reauthenticationRequired)
        var states = await gate.states().makeAsyncIterator()
        let work = try #require(await gate.begin())

        await gate.acknowledgeNotice()
        await gate.acknowledgeNotice()
        _ = await gate.commitIsolated(work) { gate in gate.publish(.member) }

        #expect(await states.next() == .guest(notice: .reauthenticationRequired))
        #expect(await states.next() == .guest(notice: nil))
        #expect(await states.next() == .member)
    }

    @Test("게스트가 아니면 안내를 지워도 상태를 바꾸지 않는다")
    func acknowledgesOnlyGuest() async throws {
        let gate = SessionGate(clock: ManualClock())
        await gate.acknowledgeNotice()
        #expect(await gate.state == .pending)

        let work = try #require(await gate.begin())
        _ = await gate.commitIsolated(work) { gate in gate.publish(.member) }
        await gate.acknowledgeNotice()
        #expect(await gate.state == .member)
    }

    @Test("장벽을 닫으면 등록된 작업을 취소하고 끝나기를 기다린다")
    func cancelsRegisteredWork() async throws {
        let clock = ManualClock()
        let gate = SessionGate(clock: clock)
        let work = try #require(await gate.begin())
        let task = try #require(
            await gate.start(work) {
                // 취소되면 바로 끝나는 작업입니다.
                try? await clock.sleep(for: .seconds(100))
                return Task.isCancelled
            }
        )
        #expect(await waitUntil { clock.pendingSleepCount == 1 })

        await gate.closeBarrier()

        #expect(await task.value)
        #expect(await gate.start(work) { true } == nil)
    }

    @Test("취소에 응하지 않는 작업은 3초까지만 기다린다")
    func stopsWaitingAfterTimeout() async throws {
        let clock = ManualClock()
        let gate = SessionGate(clock: clock)
        let latch = Latch()
        let work = try #require(await gate.begin())
        _ = await gate.start(work) { await latch.wait() }
        let closed = Mutex(false)

        let closing = Task {
            await gate.closeBarrier()
            closed.withLock { $0 = true }
        }
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        clock.advance(by: .seconds(2))
        #expect(!closed.withLock { $0 })
        clock.advance(by: .seconds(1))
        await closing.value

        #expect(closed.withLock { $0 })
        latch.open()
    }

    @Test("종료 요청은 세대마다 한 번이고 끝난 세대에서는 보내지 않는다")
    func sendsOneTerminationRequestPerGeneration() async throws {
        let gate = SessionGate(clock: ManualClock())
        let old = try #require(await gate.begin())
        await gate.closeBarrier()
        await gate.reopen(notice: nil)
        let current = try #require(await gate.begin())

        await gate.requestTermination(.reauthenticationRequired, for: old)
        await gate.requestTermination(.accountSuspended, for: current)
        await gate.requestTermination(.reauthenticationRequired, for: current)

        var requests = gate.terminationRequests.makeAsyncIterator()
        let request = try #require(await requests.next())
        #expect(request.notice == .accountSuspended)
        #expect(await gate.isPending(request))
        #expect(await gate.begin() == nil)
        #expect(await gate.commit(current) { true } == nil)

        await gate.closeBarrier()
        await gate.reopen(notice: nil)
        await gate.requestTermination(.tokenPersistenceFailed, for: try #require(await gate.begin()))
        #expect(await requests.next()?.notice == .tokenPersistenceFailed)
    }

    @Test("장벽을 닫은 뒤 읽은 종료 요청은 다시 로그인한 세션을 끝내지 않는다")
    func staleRequestIsNotPending() async throws {
        let gate = SessionGate(clock: ManualClock())
        await gate.requestTermination(.reauthenticationRequired, for: try #require(await gate.begin()))
        await gate.closeBarrier()
        await gate.reopen(notice: .reauthenticationRequired)

        var requests = gate.terminationRequests.makeAsyncIterator()
        let request = try #require(await requests.next())

        #expect(!(await gate.isPending(request)))
        #expect(await gate.begin() != nil)
    }
}
