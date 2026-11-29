import Foundation
import ManyakAuth
import ManyakCommon
import ManyakTesting
import Synchronization
import Testing

@testable import ManyakMy

@MainActor
@Suite("마이 Store")
struct MyStoreTests {
    /// 대역 HTTP 세션은 `stub`이 해제되면 무효가 되므로 테스트가 끝날 때까지 이 값을 잡아 둡니다.
    private struct Fixture {
        let store: MyStore
        let repository: MemberProfileRepository
        let stub: HTTPStub
        let clock: ManualClock
        let analytics: AnalyticsLog
    }

    private func makeStore(
        _ handler: @escaping HTTPStub.Handler = { _ in .json(meBody()) },
        policy: CreditPolicy? = .sample,
        signOut: @escaping @Sendable () async -> Void = {}
    ) -> Fixture {
        let stub = HTTPStub(handler: handler)
        let clock = ManualClock()
        let repository = MemberProfileRepository(
            client: makeAuthorizedClient(stub),
            gate: SessionGate(clock: clock),
            suites: makeSuites(),
            clock: clock
        )
        let analytics = AnalyticsLog()
        let store = MyStore(
            profiles: repository,
            policy: StubPolicy(policy),
            analytics: analytics,
            appVersion: "1.0.0",
            signOut: signOut
        )
        return Fixture(store: store, repository: repository, stub: stub, clock: clock, analytics: analytics)
    }

    @Test("처음 보이면 진입을 한 번 기록하고 회원 정보와 초대 보상을 보인다")
    func firstAppearanceLoadsProfile() async throws {
        let fixture = makeStore()
        let store = fixture.store
        let stub = fixture.stub
        let analytics = fixture.analytics

        store.send(.appeared)

        #expect(await waitUntil { store.state.profile != nil })
        #expect(store.state.header == .loaded(try #require(store.state.profile)))
        #expect(store.state.inputs.inviteReward == 2_000)
        #expect(analytics.names == ["client_account_viewed"])
        #expect(stub.requests.count == 1)
    }

    @Test("보이는 동안 다시 불린 onAppear와 5초 안의 복귀는 다시 읽지 않고 5초가 지난 복귀는 다시 읽는다")
    func rootDisplayRefreshes() async throws {
        let fixture = makeStore()
        let store = fixture.store
        let repository = fixture.repository
        let stub = fixture.stub
        let clock = fixture.clock
        let analytics = fixture.analytics
        store.send(.appeared)
        #expect(await waitUntil { stub.requests.count == 1 && repository.profile != nil && !repository.isRefreshing })

        store.send(.appeared)
        store.send(.disappeared)
        store.send(.appeared)
        clock.advance(by: .seconds(4))
        store.send(.disappeared)
        store.send(.appeared)
        try await Task.sleep(for: .milliseconds(50))
        #expect(stub.requests.count == 1)

        clock.advance(by: .seconds(2))
        store.send(.disappeared)
        store.send(.appeared)
        #expect(await waitUntil { stub.requests.count == 2 })
        #expect(analytics.names == ["client_account_viewed"])
    }

    @Test("마이가 보이는 중의 포그라운드 복귀만 다시 읽고 가려진 동안의 복귀는 읽지 않는다")
    func foregroundRefreshesOnlyWhenVisible() async throws {
        let fixture = makeStore()
        let store = fixture.store
        let repository = fixture.repository
        let stub = fixture.stub
        let clock = fixture.clock
        // 요청이 도착한 것만으로는 직전 성공 시각이 아직 기록되지 않았을 수 있어 응답 반영까지 기다립니다.
        func settled(_ count: Int) async -> Bool {
            await waitUntil { stub.requests.count == count && repository.profile != nil && !repository.isRefreshing }
        }
        store.send(.appeared)
        #expect(await settled(1))
        clock.advance(by: .seconds(6))

        store.send(.disappeared)
        store.send(.enteredBackground)
        store.send(.becameActive)
        try await Task.sleep(for: .milliseconds(50))
        #expect(stub.requests.count == 1)

        store.send(.appeared)
        #expect(await settled(2))
        clock.advance(by: .seconds(6))
        store.send(.becameActive)
        try await Task.sleep(for: .milliseconds(50))
        #expect(stub.requests.count == 2)
        store.send(.enteredBackground)
        store.send(.becameActive)
        #expect(await settled(3))
    }

    @Test("받아 둔 프로필 없이 조회가 실패하면 실패 자리를 두고 다시 시도는 간격과 관계없이 읽는다")
    func failureShowsRetry() async throws {
        let fails = Mutex(true)
        let fixture = makeStore { _ in
            fails.withLock { $0 } ? .json(#"{"status":503}"#, status: 503) : .json(meBody())
        }
        let store = fixture.store
        let stub = fixture.stub
        store.send(.appeared)
        #expect(await waitUntil { store.state.header == .failed })

        fails.withLock { $0 = false }
        store.send(.retryProfile)

        #expect(await waitUntil { store.state.profile != nil })
        #expect(stub.requests.count == 2)
        #expect(!store.state.inputs.lastRefreshFailed)
    }

    @Test("다른 곳의 조회가 진행 중일 때 마이를 열면 새로 요청하지 않고 그 조회가 실패하면 실패 자리를 둔다")
    func failureOfOtherRefreshShowsRetry() async throws {
        let gates = ResponseGates()
        let fixture = makeStore { _ in
            _ = try await gates.wait()
            return .json(#"{"status":503}"#, status: 503)
        }
        let startup = Task { try await fixture.repository.refresh() }
        #expect(await waitUntil { gates.arrivals == 1 })

        fixture.store.send(.appeared)
        try await Task.sleep(for: .milliseconds(50))
        #expect(fixture.store.state.header == .loading)
        gates.open(1)
        _ = try await startup.value

        #expect(await waitUntil { fixture.store.state.header == .failed })
        #expect(fixture.stub.requests.count == 1)
    }

    @Test("받아 둔 프로필이 있으면 다시 읽기가 실패해도 프로필을 그대로 보인다")
    func failureKeepsLoadedProfile() async throws {
        let fails = Mutex(false)
        let fixture = makeStore { _ in
            fails.withLock { $0 } ? .json(#"{"status":503}"#, status: 503) : .json(meBody())
        }
        let store = fixture.store
        let stub = fixture.stub
        let clock = fixture.clock
        store.send(.appeared)
        #expect(await waitUntil { store.state.profile != nil && !store.state.inputs.isRefreshing })
        fails.withLock { $0 = true }
        clock.advance(by: .seconds(6))

        store.send(.disappeared)
        store.send(.appeared)
        #expect(await waitUntil { stub.requests.count == 2 })
        try await Task.sleep(for: .milliseconds(50))

        #expect(store.state.header == .loaded(try #require(store.state.profile)))
    }

    @Test("다른 화면이 저장소를 다시 읽으면 마이도 같은 잔액을 보인다")
    func mirrorsRepository() async throws {
        let balance = Mutex(1_200)
        let fixture = makeStore { _ in .json(meBody(balance: balance.withLock { $0 })) }
        let store = fixture.store
        let repository = fixture.repository
        store.send(.appeared)
        #expect(await waitUntil { store.state.profile?.creditBalance == 1_200 })

        balance.withLock { $0 = 1_900 }
        _ = try await repository.refreshMemberCredit()

        #expect(await waitUntil { store.state.profile?.creditBalance == 1_900 })
    }

    @Test("충전은 진입 이벤트를 남기고 이동은 화면이 한다")
    func chargeTracksEvent() async throws {
        let fixture = makeStore()
        let store = fixture.store
        let analytics = fixture.analytics

        store.send(.chargeTapped)

        #expect(await waitUntil { analytics.names == ["client_account_creditChargeButton_clicked"] })
    }

    @Test("로그아웃은 이벤트를 먼저 남긴 뒤 종료를 한 번만 시작하고 잠금을 풀지 않는다")
    func logoutTracksBeforeSignOut() async throws {
        let calls = Mutex(0)
        let seen = Mutex<[String]>([])
        let analytics = AnalyticsLog()
        let stub = HTTPStub { _ in .json(meBody()) }
        let clock = ManualClock()
        let store = MyStore(
            profiles: MemberProfileRepository(
                client: makeAuthorizedClient(stub),
                gate: SessionGate(clock: clock),
                suites: makeSuites(),
                clock: clock
            ),
            policy: StubPolicy(.sample),
            analytics: analytics,
            appVersion: nil,
            signOut: {
                calls.withLock { $0 += 1 }
                seen.withLock { $0 = analytics.names }
            }
        )

        store.send(.logout)
        store.send(.logout)

        #expect(await waitUntil { calls.withLock { $0 } == 1 })
        try await Task.sleep(for: .milliseconds(50))
        #expect(calls.withLock { $0 } == 1)
        #expect(seen.withLock { $0 } == ["client_account_logoutButton_clicked"])
        #expect(store.state.isLoggingOut)
    }
}
