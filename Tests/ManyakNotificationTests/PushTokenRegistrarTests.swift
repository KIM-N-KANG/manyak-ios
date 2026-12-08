import ManyakAuth
import ManyakCommon
import ManyakNetwork
import ManyakTesting
import Testing

@testable import ManyakNotification

@MainActor
struct PushTokenRegistrarTests {
    private let tokens = FakePushTokens(token: "token-a")
    private let requests = FakePushTokenRequests()
    private let clock = ManualClock()
    private let record = makeDeletionRecord()

    private func makeRegistrar(gate: SessionGate) -> PushTokenRegistrar {
        PushTokenRegistrar(tokens: tokens, requests: requests, gate: gate, clock: clock, pendingDeletion: record)
    }

    @Test("열기 전에는 등록하지 않고, 열면 같은 세대의 같은 토큰을 한 번만 등록한다")
    func registersOncePerGenerationAndToken() async {
        let registrar = makeRegistrar(gate: SessionGate(clock: clock))

        registrar.retry()
        #expect(requests.registered.isEmpty)

        registrar.open()
        #expect(await waitUntil { requests.registered == ["token-a"] })
        registrar.retry()
        registrar.open()
        try? await Task.sleep(for: .milliseconds(50))
        #expect(requests.registered == ["token-a"])
    }

    @Test("토큰이 바뀌면 새 토큰을 등록한다")
    func registersRefreshedToken() async {
        let registrar = makeRegistrar(gate: SessionGate(clock: clock))
        let observing = Task { await registrar.observeTokenUpdates() }
        defer { observing.cancel() }
        registrar.open()
        #expect(await waitUntil { requests.registered == ["token-a"] })

        tokens.refresh(to: "token-b")

        #expect(await waitUntil { requests.registered == ["token-a", "token-b"] })
    }

    @Test("등록 성공은 기기 토큰 삭제 미완료 표시를 지운다")
    func successClearsPendingDeletion() async {
        record.mark()
        let registrar = makeRegistrar(gate: SessionGate(clock: clock))

        registrar.open()

        #expect(await waitUntil { !record.isPending })
    }

    @Test("403은 정지 계정 종료를 요청한다")
    func suspendedAccountRequestsTermination() async {
        let gate = SessionGate(clock: clock)
        requests.setRegisterResult(.failure(.accountSuspended))
        let registrar = makeRegistrar(gate: gate)
        var iterator = gate.terminationRequests.makeAsyncIterator()

        registrar.open()

        #expect(await iterator.next()?.notice == .accountSuspended)
    }

    @Test("400으로 거절한 토큰은 다시 보내지 않고 네트워크 실패는 다시 시도한다")
    func retriesOnlyRecoverableFailures() async {
        let registrar = makeRegistrar(gate: SessionGate(clock: clock))
        requests.setRegisterResult(.failure(.server(status: 400, code: "BAD_REQUEST", requestId: nil)))
        registrar.open()
        #expect(await waitUntil { requests.registered.count == 1 })
        registrar.retry()
        try? await Task.sleep(for: .milliseconds(50))
        #expect(requests.registered.count == 1)

        registrar.close()
        requests.setRegisterResult(.failure(.network))
        registrar.open()
        #expect(await waitUntil { requests.registered.count == 2 })
        registrar.retry()
        #expect(await waitUntil { requests.registered.count == 3 })
    }

    @Test("동의가 필요한 403은 세션을 끝내지 않는다")
    func consentRequiredDoesNotSuspend() {
        let error = PushTokenAPI.registerError(HTTPErrorResponse(status: 403, code: "CONSENT_REQUIRED", requestId: nil))
        #expect(error == .server(status: 403, code: "CONSENT_REQUIRED", requestId: nil))
        #expect(
            PushTokenAPI.registerError(HTTPErrorResponse(status: 403, code: nil, requestId: nil)) == .accountSuspended
        )
    }

    @Test("닫으면 진행 중 등록과 기다리던 계기를 모두 버리고 늦은 성공을 기록하지 않는다")
    func closeCancelsQueuedWork() async {
        let registrar = makeRegistrar(gate: SessionGate(clock: clock))
        requests.holdRegisters()
        registrar.open()
        #expect(await waitUntil { requests.registered.count == 1 })
        registrar.retry()

        registrar.close()
        requests.releaseRegisters()
        record.mark()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(requests.registered.count == 1)
        #expect(record.isPending)
    }

    @Test("로그아웃은 등록 성공 여부와 관계없이 지금 토큰의 서버 삭제를 시도하고 등록을 닫는다")
    func signOutDeletesCurrentToken() async {
        let registrar = makeRegistrar(gate: SessionGate(clock: clock))

        await registrar.closeAndDeleteServerToken()
        registrar.retry()
        try? await Task.sleep(for: .milliseconds(50))

        #expect(requests.deleted == ["token-a"])
        #expect(requests.registered.isEmpty)
    }

    @Test("서버 삭제가 3초 안에 끝나지 않으면 기다리지 않는다")
    func signOutGivesUpAfterDeadline() async {
        let registrar = makeRegistrar(gate: SessionGate(clock: clock))
        requests.holdDeletes()

        let signingOut = Task { await registrar.closeAndDeleteServerToken() }
        #expect(await waitUntil { requests.deleted.count == 1 && clock.pendingSleepCount == 1 })
        clock.advance(by: .seconds(3))

        await signingOut.value
    }
}
