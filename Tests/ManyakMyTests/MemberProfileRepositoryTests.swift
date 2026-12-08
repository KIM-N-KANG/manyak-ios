import Foundation
import ManyakAuth
import ManyakCommon
import ManyakTesting
import Synchronization
import Testing

@testable import ManyakMy

@MainActor
@Suite("회원 정보 저장소")
struct MemberProfileRepositoryTests {
    private func makeRepository(
        _ stub: HTTPStub,
        gate: SessionGate = SessionGate(clock: ManualClock()),
        suites: UserDefaultsSuites = makeSuites(),
        clock: ManualClock = ManualClock()
    ) -> MemberProfileRepository {
        MemberProfileRepository(client: makeAuthorizedClient(stub), gate: gate, suites: suites, clock: clock)
    }

    @Test("세션 조회로 프로필, 잔액, 출석 여부와 연동 목록을 Google, 카카오, Apple 순으로 받고 모르는 제공자는 뺀다")
    func refreshDecodesProfile() async throws {
        let stub = HTTPStub { _ in .json(meBody(linked: ["NAVER", "apple", "kakao", "Google"])) }
        let repository = makeRepository(stub)

        let profile = try await repository.refresh().get()

        #expect(profile.nickname == "이야기꾼")
        #expect(profile.linkedProviders == [.google, .kakao, .apple])
        #expect(profile.profileThumbnail == Data([0, 1, 2]))
        #expect(repository.memberCredit == MemberCredit(balance: 1_200, attendedToday: false))
        #expect(stub.requests.first?.url?.absoluteString == "https://dev-api.manyak.app/api/v1/auth/me")
        #expect(stub.requests.first?.value(forHTTPHeaderField: "Authorization") == "Bearer access-1")
    }

    @Test("마지막 응답을 회원 suite에 두고 다시 실행하면 첫 조회가 끝나기 전에 그 값을 보인다")
    func restoresCacheOnNextLaunch() async throws {
        let suites = makeSuites()
        let firstStub = HTTPStub { _ in .json(meBody(nickname: "첫실행")) }
        let first = makeRepository(firstStub, suites: suites)
        try await first.refresh().get()
        withExtendedLifetime(firstStub) {}

        let gates = ResponseGates()
        let stub = HTTPStub { _ in
            _ = try await gates.wait()
            return .json(meBody(nickname: "새값"))
        }
        let relaunched = makeRepository(stub, suites: suites)
        #expect(relaunched.profile == nil)
        let refresh = Task { try await relaunched.refresh() }
        #expect(await waitUntil { gates.arrivals == 1 })
        #expect(relaunched.profile?.nickname == "첫실행")
        #expect(relaunched.isRefreshing)
        gates.open(1)
        _ = try await refresh.value

        #expect(relaunched.profile?.nickname == "새값")
        #expect(!relaunched.isRefreshing)
    }

    @Test("실패하면 받아 둔 값을 유지하고 실패를 돌려준다")
    func keepsProfileOnFailure() async throws {
        let fails = Mutex(false)
        let stub = HTTPStub { _ in
            fails.withLock { $0 } ? .json(#"{"status":500}"#, status: 500) : .json(meBody())
        }
        let repository = makeRepository(stub)
        try await repository.refresh().get()
        fails.withLock { $0 = true }

        let result = try await repository.refreshMemberCredit()

        #expect(result.failure == .server(status: 500, code: nil, requestId: nil))
        #expect(repository.profile?.nickname == "이야기꾼")
    }

    @Test("나중에 시작한 요청의 응답을 앞 요청의 늦은 응답이 메모리와 캐시에서 덮지 않고 앞 요청은 지금 값을 받는다")
    func laterRequestWins() async throws {
        let gates = ResponseGates()
        let stub = HTTPStub { _ in
            let index = try await gates.wait()
            return .json(meBody(balance: index * 100, attendedToday: index == 2))
        }
        let suites = makeSuites()
        let repository = makeRepository(stub, suites: suites)

        let first = Task { try await repository.refreshMemberCredit() }
        #expect(await waitUntil { gates.arrivals == 1 })
        let second = Task { try await repository.refreshMemberCredit() }
        #expect(await waitUntil { gates.arrivals == 2 })
        gates.open(2)
        #expect(try await second.value.get() == MemberCredit(balance: 200, attendedToday: true))
        gates.open(1)

        #expect(try await first.value.get() == MemberCredit(balance: 200, attendedToday: true))
        #expect(repository.memberCredit == MemberCredit(balance: 200, attendedToday: true))
        let failing = HTTPStub { _ in .json(#"{"status":500}"#, status: 500) }
        let relaunched = makeRepository(failing, suites: suites)
        _ = try await relaunched.refresh()
        #expect(relaunched.memberCredit == MemberCredit(balance: 200, attendedToday: true))
        withExtendedLifetime(failing) {}
    }

    @Test("종료 장벽이 닫히면 그 전에 보낸 요청의 응답을 메모리와 캐시에 쓰지 않고 장벽이 닫힌 동안에는 요청하지 않는다")
    func barrierDropsResponse() async throws {
        let gates = ResponseGates()
        let stub = HTTPStub { _ in
            _ = try await gates.wait()
            return .json(meBody())
        }
        let gate = SessionGate(clock: ManualClock())
        let suites = makeSuites()
        let repository = makeRepository(stub, gate: gate, suites: suites)

        let late = Task { try await repository.refresh() }
        #expect(await waitUntil { gates.arrivals == 1 })
        await gate.closeBarrier()
        gates.open(1)

        #expect(try await late.value.failure == .unauthorized)
        #expect(try await repository.refresh().failure == .unauthorized)
        #expect(repository.profile == nil)
        #expect(suites.member.data(forKey: MemberProfileRepository.cacheKey) == nil)
        #expect(stub.requests.count == 1)
    }

    @Test("로그아웃 정리는 값을 비우고 정리 전에 보낸 요청의 늦은 응답은 다음 회원에게 쓰지 않는다")
    func clearDropsLateResponse() async throws {
        let gates = ResponseGates()
        let stub = HTTPStub { _ in
            _ = try await gates.wait()
            return .json(meBody())
        }
        let repository = makeRepository(stub)
        gates.open(1)
        try await repository.refresh().get()

        let late = Task { try await repository.refresh() }
        #expect(await waitUntil { gates.arrivals == 2 })
        #expect(await repository.clearUserData())
        #expect(repository.profile == nil)
        gates.open(2)
        _ = try await late.value

        #expect(repository.profile == nil)
        #expect(repository.storeName == "my-member-profile")
        // 버린 늦은 응답은 직전 성공이 아니라서 다음 회원의 화면 표시 조회를 막지 않습니다.
        gates.open(3)
        #expect(try await repository.refreshForDisplay() != nil)
    }

    @Test("화면 표시의 다시 읽기는 직전 성공 뒤 5초 안이거나 다른 요청이 진행 중이면 보내지 않는다")
    func displayRefreshIsThrottled() async throws {
        let gates = ResponseGates()
        let stub = HTTPStub { _ in
            _ = try await gates.wait()
            return .json(meBody())
        }
        let clock = ManualClock()
        let repository = makeRepository(stub, clock: clock)
        gates.open(1)
        #expect(try await repository.refreshForDisplay() != nil)

        clock.advance(by: .seconds(4))
        #expect(try await repository.refreshForDisplay() == nil)
        clock.advance(by: .seconds(1))
        let running = Task { try await repository.refreshForDisplay() }
        #expect(await waitUntil { gates.arrivals == 2 })
        #expect(try await repository.refreshForDisplay() == nil)
        gates.open(2)
        #expect(try await running.value != nil)
        #expect(stub.requests.count == 2)
    }
}

extension Result {
    var failure: Failure? {
        if case .failure(let error) = self { return error }
        return nil
    }
}
