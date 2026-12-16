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
        linker: FakeLinker = FakeLinker(),
        themes: FakeThemes = FakeThemes(),
        isMember: @escaping @MainActor () -> Bool = { true },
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
            source: repository,
            linker: linker,
            themes: themes,
            policy: StubPolicy(policy),
            analytics: analytics,
            appVersion: "1.0.0",
            isMember: isMember,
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

    @Test("게스트는 회원 정보를 읽지 않고 로그인 버튼 머리글을 보며 누르면 기록한다")
    func guestHeader() async throws {
        let fixture = makeStore(isMember: { false })
        let store = fixture.store

        store.send(.appeared)
        store.send(.enteredBackground)
        store.send(.becameActive)
        store.send(.retryProfile)
        store.send(.loginTapped)

        #expect(
            await waitUntil {
                fixture.analytics.names == ["client_account_viewed", "client_account_loginButton_clicked"]
            }
        )
        #expect(store.state.header == .guest)
        #expect(fixture.stub.requests.isEmpty)
    }

    @Test("마이를 보는 동안 회원이 되면 셸이 읽은 프로필을 머리글에 보인다")
    func guestBecomesMember() async throws {
        let member = MemberFlag()
        let fixture = makeStore(isMember: { member.isMember })
        let store = fixture.store
        store.send(.appeared)
        #expect(await waitUntil { fixture.analytics.names == ["client_account_viewed"] })
        #expect(store.state.header == .guest)

        member.isMember = true
        #expect(await waitUntil { store.state.header == .loading })
        _ = try await fixture.repository.refresh()
        #expect(await waitUntil { store.state.profile != nil })
        #expect(store.state.header == .loaded(try #require(store.state.profile)))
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
            source: MemberProfileRepository(
                client: makeAuthorizedClient(stub),
                gate: SessionGate(clock: clock),
                suites: makeSuites(),
                clock: clock
            ),
            linker: FakeLinker(),
            themes: FakeThemes(),
            policy: StubPolicy(.sample),
            analytics: analytics,
            appVersion: nil,
            isMember: { true },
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

    @Test("연동은 확인창을 거쳐 첫 연동 제공자로 재인증하고 성공하면 알린 뒤 회원 정보를 다시 읽는다")
    func linksAfterConfirm() async throws {
        let linker = FakeLinker()
        let fixture = makeStore(linker: linker)
        let effects = CollectedEffects(fixture.store.effects())
        fixture.store.send(.appeared)
        #expect(await waitUntil { fixture.store.state.profile != nil })
        let requestsBefore = fixture.stub.requests.count

        fixture.store.send(.requestLink(.kakao))
        fixture.store.send(.confirmLink(.kakao))

        #expect(await waitUntil { linker.calls.count == 1 && fixture.store.state.isLinking })
        #expect(linker.calls.first == FakeLinker.Call(current: .google, target: .kakao))
        linker.results.finish(.success(()))
        #expect(await waitUntil { effects.received == [.linked(.kakao)] && !fixture.store.state.isLinking })
        #expect(await waitUntil { fixture.stub.requests.count == requestsBefore + 1 })
        #expect(fixture.store.state.linkTarget == nil)
        #expect(fixture.analytics.names.contains("client_account_linkAccountButton_clicked"))
    }

    @Test("제공자 화면 취소는 안내 없이 닫고 다른 회원에 연동된 계정은 안내창을 띄운다")
    func linkFailures() async throws {
        let linker = FakeLinker()
        let fixture = makeStore(linker: linker)
        let effects = CollectedEffects(fixture.store.effects())
        fixture.store.send(.appeared)
        #expect(await waitUntil { fixture.store.state.profile != nil })

        fixture.store.send(.requestLink(.kakao))
        fixture.store.send(.confirmLink(.kakao))
        #expect(await waitUntil { linker.calls.count == 1 })
        linker.results.finish(.failure(.providerCancelled))
        #expect(await waitUntil { !fixture.store.state.isLinking && fixture.store.state.linkTarget == nil })
        #expect(effects.received.isEmpty)

        fixture.store.send(.requestLink(.kakao))
        fixture.store.send(.confirmLink(.kakao))
        #expect(await waitUntil { linker.calls.count == 2 })
        linker.results.finish(
            .failure(.server(status: 409, code: "SOCIAL_ACCOUNT_LINKED_TO_OTHER_USER", requestId: nil))
        )
        #expect(await waitUntil { fixture.store.state.showsLinkedToOtherUser })
        fixture.store.send(.dismissLinkedToOtherUser)
        #expect(await waitUntil { !fixture.store.state.showsLinkedToOtherUser })

        fixture.store.send(.requestLink(.kakao))
        fixture.store.send(.confirmLink(.kakao))
        #expect(await waitUntil { linker.calls.count == 3 })
        linker.results.finish(.failure(.server(status: 403, code: "REAUTH_FAILED", requestId: nil)))
        #expect(await waitUntil { effects.received == [.linkFailed] })
    }

    @Test("이미 연동된 계정이면 알리고 회원 정보를 다시 읽는다")
    func alreadyLinkedRefreshes() async throws {
        let linker = FakeLinker()
        let fixture = makeStore(linker: linker)
        let effects = CollectedEffects(fixture.store.effects())
        fixture.store.send(.appeared)
        #expect(await waitUntil { fixture.store.state.profile != nil })
        let requestsBefore = fixture.stub.requests.count

        fixture.store.send(.requestLink(.kakao))
        fixture.store.send(.dismissLink)
        fixture.store.send(.confirmLink(.kakao))
        #expect(await waitUntil { linker.calls.count == 1 })
        linker.results.finish(.failure(.server(status: 409, code: "PROVIDER_ALREADY_LINKED", requestId: nil)))

        #expect(await waitUntil { effects.received == [.alreadyLinked] })
        #expect(await waitUntil { fixture.stub.requests.count == requestsBefore + 1 })
    }

    @Test("테마 메뉴에서 고른 값을 저장하고 바뀐 값을 보인다")
    func selectsTheme() async throws {
        let themes = FakeThemes()
        let fixture = makeStore(themes: themes)
        fixture.store.send(.appeared)

        fixture.store.send(.selectTheme(.dark))
        #expect(await waitUntil { fixture.store.state.themeMode == .dark })
        fixture.store.send(.selectTheme(.light))
        fixture.store.send(.selectTheme(.system))
        #expect(await waitUntil { fixture.store.state.themeMode == .system })
        #expect(themes.saved == [.dark, .light, .system])
    }
}

/// 연동 대역입니다. 결과는 테스트가 끝낼 때까지 붙잡습니다.
final class FakeLinker: AccountLinking {
    struct Call: Equatable {
        let current: AuthProvider
        let target: AuthProvider
    }

    private let recorded = Mutex<[Call]>([])
    let results = AsyncGate<DomainResult<Void>>()

    var calls: [Call] { recorded.withLock { $0 } }

    func link(current: AuthProvider, target: AuthProvider) async throws(CancellationError) -> DomainResult<Void> {
        recorded.withLock { $0.append(Call(current: current, target: target)) }
        return await results.wait()
    }
}

/// 테마 저장소 대역입니다. 바뀐 값을 흐름으로 냅니다.
final class FakeThemes: ThemeModeAccess {
    private struct Box {
        var mode = ThemeMode.system
        var saved: [ThemeMode] = []
        var continuations: [AsyncStream<ThemeMode>.Continuation] = []
    }

    private let state = Mutex(Box())

    var themeMode: ThemeMode { state.withLock { $0.mode } }
    var saved: [ThemeMode] { state.withLock { $0.saved } }

    func setThemeMode(_ mode: ThemeMode) {
        let continuations = state.withLock {
            $0.mode = mode
            $0.saved.append(mode)
            return $0.continuations
        }
        for continuation in continuations {
            continuation.yield(mode)
        }
    }

    func themeModes() -> AsyncStream<ThemeMode> {
        let (stream, continuation) = AsyncStream.makeStream(of: ThemeMode.self)
        let mode = state.withLock {
            $0.continuations.append(continuation)
            return $0.mode
        }
        continuation.yield(mode)
        return stream
    }
}
