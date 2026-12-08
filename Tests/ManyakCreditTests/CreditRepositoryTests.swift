import Foundation
import ManyakAuth
import ManyakCommon
import ManyakTesting
import Synchronization
import Testing

@testable import ManyakCredit

private let policyBody = """
    {"signupReward":1000,"inviteReward":2000,"inviteMonthlyCap":10,"attendanceReward":250,
     "storyCreationCost":250,"chatTurnCost":20,"chatImageCost":0}
    """

private func trialsBody(chatTurnUsed: Int) -> String {
    """
    {"chatTurn":{"used":\(chatTurnUsed),"limit":5},"chatImage":{"used":0,"limit":5},
     "storyCreation":{"used":1,"limit":1},"storylineGeneration":{"used":0,"limit":null}}
    """
}

/// 응답 순서를 테스트가 정합니다. 요청은 들어온 순서(1부터)의 문을 받고 그 문이 열릴 때까지 기다립니다.
private final class ResponseGates: Sendable {
    private let opened = Mutex<Set<Int>>([])
    private let arrived = Mutex(0)

    var arrivals: Int { arrived.withLock { $0 } }

    func open(_ index: Int) {
        opened.withLock { _ = $0.insert(index) }
    }

    func wait() async throws -> Int {
        let index = arrived.withLock {
            $0 += 1
            return $0
        }
        while !opened.withLock({ $0.contains(index) }) {
            try await Task.sleep(for: .milliseconds(1))
        }
        return index
    }
}

@MainActor
@Suite("정책 저장소")
struct CreditPolicyRepositoryTests {
    @Test("처음 조회가 실패하면 임의 금액 없이 비어 있고 받은 뒤 실패하면 받은 값을 유지한다")
    func keepsPolicyOnFailure() async throws {
        let attempts = Mutex(0)
        let stub = HTTPStub { _ in
            let attempt = attempts.withLock {
                $0 += 1
                return $0
            }
            return attempt == 2 ? .json(policyBody) : .json(#"{"status":500}"#, status: 500)
        }
        let repository = CreditPolicyRepository(client: makeClient(stub))

        try await repository.refresh()
        #expect(repository.policy == nil)
        try await repository.refresh()
        let policy = try #require(repository.policy)
        try await repository.refresh()

        #expect(repository.policy == policy)
        #expect(policy.attendanceReward == 250)
        #expect(policy.storyCreationCost == 250)
        #expect(stub.requests.first?.url?.absoluteString == "https://dev-api.manyak.app/api/v1/credits/policies")
        #expect(stub.requests.first?.value(forHTTPHeaderField: "Authorization") == nil)
    }
}

@MainActor
@Suite("체험 저장소")
struct TrialsRepositoryTests {
    @Test("받은 사용량으로 잔여와 무제한을 계산하고 실패하면 받은 값을 유지한다")
    func refreshesTrials() async throws {
        let fails = Mutex(false)
        let stub = HTTPStub { _ in
            fails.withLock { $0 } ? .json(#"{"status":500}"#, status: 500) : .json(trialsBody(chatTurnUsed: 2))
        }
        let repository = TrialsRepository(client: makeAuthorizedClient(stub), gate: SessionGate(clock: ManualClock()))
        #expect(repository.trials == nil)

        try await repository.refresh()
        fails.withLock { $0 = true }
        try await repository.refresh()

        let trials = try #require(repository.trials)
        #expect(trials.chatTurn.remaining == 3)
        #expect(trials.storyCreation.isFree == false)
        #expect(trials.storylineGeneration.isFree)
        #expect(stub.requests.first?.value(forHTTPHeaderField: "Authorization") == "Bearer access-1")
    }

    @Test("로그아웃 정리는 값을 비우고 정리 전에 보낸 요청의 늦은 응답은 다음 회원에게 쓰지 않는다")
    func clearDropsLateResponse() async throws {
        let gates = ResponseGates()
        let stub = HTTPStub { _ in
            _ = try await gates.wait()
            return .json(trialsBody(chatTurnUsed: 4))
        }
        let repository = TrialsRepository(client: makeAuthorizedClient(stub), gate: SessionGate(clock: ManualClock()))
        gates.open(1)
        try await repository.refresh()
        #expect(repository.trials != nil)

        let late = Task { try await repository.refresh() }
        #expect(await waitUntil { gates.arrivals == 2 })
        #expect(await repository.clearUserData())
        #expect(repository.trials == nil)
        gates.open(2)
        try await late.value

        #expect(repository.trials == nil)
        #expect(repository.storeName == "credit-trials")
    }

    @Test("종료 장벽이 닫히면 그 전에 보낸 요청의 응답을 쓰지 않고 장벽이 닫힌 동안에는 요청하지 않는다")
    func barrierDropsResponse() async throws {
        let gates = ResponseGates()
        let stub = HTTPStub { _ in
            _ = try await gates.wait()
            return .json(trialsBody(chatTurnUsed: 4))
        }
        let gate = SessionGate(clock: ManualClock())
        let repository = TrialsRepository(client: makeAuthorizedClient(stub), gate: gate)

        let late = Task { try await repository.refresh() }
        #expect(await waitUntil { gates.arrivals == 1 })
        await gate.closeBarrier()
        gates.open(1)
        try await late.value
        try await repository.refresh()

        #expect(repository.trials == nil)
        #expect(stub.requests.count == 1)
    }

    @Test("나중에 보낸 요청보다 늦게 온 앞 요청의 응답은 쓰지 않는다")
    func dropsOutOfOrderResponse() async throws {
        let gates = ResponseGates()
        let stub = HTTPStub { _ in
            let index = try await gates.wait()
            return .json(trialsBody(chatTurnUsed: index))
        }
        let repository = TrialsRepository(client: makeAuthorizedClient(stub), gate: SessionGate(clock: ManualClock()))

        let first = Task { try await repository.refresh() }
        #expect(await waitUntil { gates.arrivals == 1 })
        let second = Task { try await repository.refresh() }
        #expect(await waitUntil { gates.arrivals == 2 })
        gates.open(2)
        try await second.value
        gates.open(1)
        try await first.value

        #expect(repository.trials?.chatTurn.used == 2)
    }

    @Test("나중 요청이 실패하면 먼저 성공한 앞 요청의 응답을 쓴다")
    func keepsEarlierSuccessWhenLaterFails() async throws {
        let gates = ResponseGates()
        let stub = HTTPStub { _ in
            let index = try await gates.wait()
            return index == 1 ? .json(trialsBody(chatTurnUsed: 1)) : .json(#"{"status":500}"#, status: 500)
        }
        let repository = TrialsRepository(client: makeAuthorizedClient(stub), gate: SessionGate(clock: ManualClock()))

        let first = Task { try await repository.refresh() }
        #expect(await waitUntil { gates.arrivals == 1 })
        let second = Task { try await repository.refresh() }
        #expect(await waitUntil { gates.arrivals == 2 })
        gates.open(1)
        try await first.value
        gates.open(2)
        try await second.value

        #expect(repository.trials?.chatTurn.used == 1)
    }
}
