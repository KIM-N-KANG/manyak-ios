import Foundation
import ManyakCommon
import ManyakTesting
import Synchronization
import Testing

@testable import ManyakAuth

@Suite("시작과 재설치 판정")
struct SessionStartTests {
    @Test("보호 데이터에 접근할 수 있을 때까지 판정하지 않고 pending을 둔다")
    func waitsForProtectedData() async throws {
        let harness = TerminationHarness()
        let latch = Latch()
        let started = Task { await harness.coordinator.start(whenProtectedDataAvailable: { await latch.wait() }) }
        try await Task.sleep(for: .milliseconds(50))

        #expect(await harness.gate.state == .pending)
        #expect(harness.storage.readCount == 0)

        latch.open()
        await started.value
        #expect(await harness.gate.state == .member)
    }

    @Test("시작하면 이전 분석 사용자를 지우고 저장된 기기 ID를 넣는다")
    func injectsDeviceIdFirst() async {
        let harness = TerminationHarness()

        await harness.start()

        #expect(harness.log.all == ["begin device id change", "set device id device-old"])
    }

    @Test("설치 표시가 있고 토큰이 있으면 회원으로 시작한다")
    func restoresMember() async {
        let harness = TerminationHarness()

        await harness.start()

        #expect(await harness.gate.state == .member)
        #expect(harness.journal.writes.isEmpty)
    }

    @Test("설치 표시가 있고 토큰이 없으면 회원 suite를 지우고 로그인 화면으로 간다")
    func clearsRestoredMemberSuite() async {
        let harness = TerminationHarness(tokens: .absent)
        harness.suites.member.set("cached", forKey: "profile")

        await harness.start()

        #expect(await harness.gate.state == .guest(notice: nil))
        #expect(harness.suites.member.string(forKey: "profile") == nil)
    }

    @Test("첫 설치에 남은 토큰이 없으면 설치 표시를 남기고 로그인 화면으로 간다")
    func recordsFirstInstallation() async {
        let harness = TerminationHarness(tokens: .absent, isInstalled: false)

        await harness.start()

        #expect(await harness.gate.state == .guest(notice: nil))
        #expect(harness.isInstalled)
        #expect(harness.journal.writes.isEmpty)
    }

    @Test(
        "재설치 첫 실행에 남은 토큰은 안내 없이 정리하고 저널 뒤에 설치 표시를 남긴다",
        arguments: [TokenReadResult.available(TerminationHarness.storedTokens), .corrupt, .unreadable]
    )
    func clearsTokensLeftByReinstall(tokens: TokenReadResult) async {
        let harness = TerminationHarness(tokens: tokens, isInstalled: false)
        harness.journal.failWrites(3)

        await harness.start()

        // 저널을 남기지 못하면 설치 표시도 남기지 않아 다음 실행이 같은 판정을 반복합니다.
        #expect(await harness.gate.state == .cleanupFailed)
        #expect(!harness.isInstalled)

        await harness.coordinator.retryCleanup()

        #expect(await harness.gate.state == .guest(notice: nil))
        #expect(harness.isInstalled)
        #expect(harness.storage.item == .absent)
    }

    @Test("저장된 토큰이 손상됐으면 재인증 안내와 함께 정리한다")
    func terminatesCorruptTokens() async {
        let harness = TerminationHarness(tokens: .corrupt)

        await harness.start()

        #expect(await harness.gate.state == .guest(notice: .reauthenticationRequired))
        #expect(harness.storage.item == .absent)
    }

    @Test("읽기 실패는 100ms와 200ms 간격으로 세 번 읽은 뒤 정리한다")
    func retriesUnreadableTokens() async {
        let harness = TerminationHarness(tokens: .unreadable)

        await harness.start()

        #expect(harness.storage.readCount >= 3)
        #expect(Array(harness.clock.recordedSleeps.prefix(2)) == [.milliseconds(100), .milliseconds(200)])
        #expect(await harness.gate.state == .guest(notice: .reauthenticationRequired))
    }

    @Test("남은 저널이 있으면 기록한 단계 다음부터 같은 기기 ID로 이어 가고 안내하지 않는다")
    func resumesJournal() async {
        let journal = TerminationJournal(generation: 7, step: .storesCleared, deviceId: "device-new")
        let harness = TerminationHarness(tokens: .absent, journal: .found(journal))

        await harness.start()

        #expect(await harness.gate.state == .guest(notice: nil))
        #expect(
            harness.log.all == [
                "begin device id change", "set device id device-old",
                "clear providers",
                "begin device id change", "replace device id", "set device id device-new",
            ]
        )
        #expect(await harness.deviceIds.value == "device-new")
        #expect(harness.journal.stored == .absent)
    }

    @Test("손상된 저널은 정리를 처음부터 다시 한다")
    func restartsDamagedJournal() async {
        let harness = TerminationHarness(journal: .damaged)

        await harness.start()

        #expect(await harness.gate.state == .guest(notice: nil))
        #expect(harness.log.count(of: "server logout refresh-1") == 1)
        #expect(harness.storage.item == .absent)
    }
}

@Suite("중앙 로그아웃과 정리")
struct SessionTerminationTests {
    @Test("로그아웃은 저널, 장벽, 서버 로그아웃, 토큰, 등록 배열, 제공자, 기기 ID 순으로 정리한다")
    func signsOutInOrder() async throws {
        let harness = TerminationHarness()
        await harness.startAsMember()

        await harness.coordinator.signOut()

        #expect(await harness.gate.state == .guest(notice: nil))
        let journal = try #require(harness.journal.writes.first)
        #expect(journal.step == .recorded)
        #expect(harness.journal.writes.map(\.step) == TerminationStep.allCases)
        #expect(Set(harness.journal.writes.map(\.deviceId)).count == 1)
        #expect(
            harness.log.all == [
                "server logout refresh-1",
                "clear profile", "clear consent",
                "clear providers",
                "begin device id change", "replace device id", "set device id \(journal.deviceId)",
            ]
        )
        #expect(harness.storage.item == .absent)
        #expect(harness.journal.stored == .absent)
        #expect(await harness.deviceIds.value == journal.deviceId)
        // 정리가 끝나면 장벽을 열어 새 로그인을 받습니다.
        #expect(await harness.gate.begin() != nil)
    }

    @Test("사용자 로그아웃만 정리 전에 회원 상태에서 준비를 부르고 탈퇴 종료는 부르지 않는다")
    func preparesOnlyUserSignOut() async {
        let signingOut = TerminationHarness(logsSignOutPreparation: true)
        await signingOut.startAsMember()
        await signingOut.coordinator.signOut()
        #expect(signingOut.log.all.first == "prepare sign out while member")

        let withdrawing = TerminationHarness(logsSignOutPreparation: true)
        await withdrawing.startAsMember()
        await withdrawing.coordinator.signOutAfterWithdrawal()
        #expect(!withdrawing.log.all.contains { $0.hasPrefix("prepare sign out") })
        #expect(await withdrawing.gate.state == .guest(notice: nil))
    }

    @Test("정리 중에는 pending을 공개하고 이전 세대의 작업을 반영하지 않는다")
    func closesBarrier() async throws {
        let harness = TerminationHarness()
        await harness.startAsMember()
        let work = try #require(await harness.gate.begin())
        var states = await harness.gate.states().makeAsyncIterator()

        await harness.coordinator.signOut()

        #expect(await states.next() == .member)
        #expect(await states.next() == .pending)
        #expect(await states.next() == .guest(notice: nil))
        #expect(await harness.gate.commit(work) { true } == nil)
    }

    @Test("저널을 남기지 못하면 아무것도 지우지 않고 정리 실패로 둔다")
    func stopsWhenJournalWriteFails() async {
        let harness = TerminationHarness()
        await harness.startAsMember()
        harness.journal.failWrites(3)

        await harness.coordinator.signOut()

        #expect(await harness.gate.state == .cleanupFailed)
        #expect(harness.clock.recordedSleeps == [.milliseconds(200), .milliseconds(400)])
        #expect(harness.log.all.isEmpty)
        #expect(harness.storage.item == .available(TerminationHarness.storedTokens))

        await harness.coordinator.retryCleanup()

        #expect(await harness.gate.state == .guest(notice: nil))
        #expect(harness.storage.item == .absent)
    }

    @Test("등록 항목이 세 번 실패하면 저널을 남긴 채 정리 실패로 두고 새 로그인을 막는다")
    func failsAfterThreeAttempts() async throws {
        let harness = TerminationHarness(failingStore: 3)
        await harness.startAsMember()

        await harness.coordinator.signOut()

        #expect(await harness.gate.state == .cleanupFailed)
        #expect(await harness.gate.begin() == nil)
        // 실패한 항목이 있어도 나머지 항목을 매번 모두 실행합니다.
        #expect(harness.log.count(of: "clear profile") == 3)
        #expect(harness.log.count(of: "clear consent") == 3)
        #expect(harness.journal.stored == .found(try #require(harness.lastJournal)))
        #expect(harness.lastJournal?.step == .tokensCleared)
        #expect(harness.log.count(of: "clear providers") == 0)

        await harness.coordinator.retryCleanup()

        #expect(await harness.gate.state == .guest(notice: nil))
        // 재시도는 남은 단계부터 하고 이미 끝낸 서버 로그아웃은 다시 보내지 않습니다.
        #expect(harness.log.count(of: "server logout refresh-1") == 1)
        #expect(harness.log.count(of: "clear providers") == 1)
    }

    @Test("제공자 정리가 끝내 실패하면 새 로그인을 막는다")
    func blocksSignInWhenProvidersFail() async {
        let harness = TerminationHarness(failingProviders: 3)
        await harness.startAsMember()

        await harness.coordinator.signOut()

        #expect(await harness.gate.state == .cleanupFailed)
        #expect(await harness.gate.begin() == nil)
        #expect(harness.log.count(of: "replace device id") == 0)
    }

    @Test("재시도 안에서 성공하면 정리를 이어 간다")
    func recoversWithinAttempts() async {
        let harness = TerminationHarness(failingStore: 2)
        await harness.startAsMember()

        await harness.coordinator.signOut()

        #expect(await harness.gate.state == .guest(notice: nil))
        #expect(harness.clock.recordedSleeps == [.milliseconds(200), .milliseconds(400)])
    }

    @Test("재발급 거절의 종료 요청은 안내와 함께 정리하고 이전 세대의 요청은 무시한다")
    func handlesTerminationRequests() async throws {
        let harness = TerminationHarness()
        await harness.startAsMember()
        let observing = Task { await harness.coordinator.observeTerminationRequests() }
        defer { observing.cancel() }
        let work = try #require(await harness.gate.begin())

        await harness.gate.requestTermination(.accountSuspended, for: work)

        #expect(await waitUntil { harness.journal.stored == .absent && harness.storage.item == .absent })
        #expect(await waitUntilState(harness.gate, .guest(notice: .accountSuspended)))
        #expect(harness.log.count(of: "server logout refresh-1") == 1)

        // 다시 로그인한 회원은 이전 세대의 요청으로 끝나지 않습니다.
        await harness.gate.requestTermination(.reauthenticationRequired, for: work)
        try await Task.sleep(for: .milliseconds(50))
        #expect(harness.journal.writes.count == TerminationStep.allCases.count)
    }

    @Test("정리 중에 다시 로그아웃해도 정리는 한 번만 한다")
    func coalescesConcurrentSignOuts() async {
        let harness = TerminationHarness()
        await harness.startAsMember()

        async let first: Void = harness.coordinator.signOut()
        async let second: Void = harness.coordinator.signOut()
        _ = await (first, second)

        #expect(await harness.gate.state == .guest(notice: nil))
        #expect(harness.log.count(of: "server logout refresh-1") == 1)
        #expect(harness.log.count(of: "clear profile") == 1)
    }

    @Test("서버 로그아웃이 응답하지 않아도 한도가 지나면 정리를 이어 간다")
    func boundsServerLogout() async throws {
        let clock = ManualClock()
        let gate = SessionGate(clock: clock)
        let latch = Latch()
        let stub = HTTPStub { _ in
            await latch.wait()
            return HTTPStub.Response(status: 204)
        }
        defer { latch.open() }
        let log = EventLog()
        let storage = FakeTokenStorage(.available(TerminationHarness.storedTokens))
        let id = UUID().uuidString
        let suites = try #require(
            UserDefaultsSuites(deviceSuiteName: "test.device.\(id)", memberSuiteName: "test.member.\(id)")
        )
        let coordinator = SessionTerminationCoordinator(
            gate: gate,
            vault: SessionTokenVault(storage: storage),
            client: makeClient(stub),
            providers: FakeProviderState(log: log),
            suites: suites,
            stores: [],
            deviceIds: FakeDeviceIdStore("device-old", log: log),
            beginDeviceIdChange: {},
            setDeviceId: { _ in },
            journal: FakeJournal(),
            clock: clock
        )

        let signingOut = Task { await coordinator.signOut() }
        #expect(await waitUntil { stub.requests.count == 1 && clock.pendingSleepCount == 1 })
        #expect(storage.item != .absent)

        clock.advance(by: SessionTerminationCoordinator.serverLogoutTimeout)
        await signingOut.value

        #expect(await gate.state == .guest(notice: nil))
        #expect(storage.item == .absent)
    }
}

/// 공개 상태가 `expected`가 될 때까지 기다립니다.
private func waitUntilState(_ gate: SessionGate, _ expected: SessionState) async -> Bool {
    for await state in await gate.states() where state == expected {
        return true
    }
    return false
}
