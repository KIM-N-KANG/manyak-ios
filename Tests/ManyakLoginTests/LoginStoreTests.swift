import ManyakAnalytics
import ManyakAuth
import ManyakCommon
import ManyakTesting
import Testing

@testable import ManyakLogin

@MainActor
@Suite("로그인 화면 Store")
struct LoginStoreTests {
    private let signIn = ControlledSignIn()
    private let session = SessionFeed(.guest(notice: nil))
    private let analytics = AnalyticsLog()

    private func makeStore() -> LoginStore {
        let session = session
        return LoginStore(signIn: signIn, sessionStates: { session.states }, analytics: analytics)
    }

    private func appearedStore() async -> LoginStore {
        let store = makeStore()
        store.send(.appeared)
        _ = await waitUntil { store.state.session == .guest(notice: nil) }
        return store
    }

    @Test("누른 버튼에만 진행 표시를 두고 두 버튼을 잠그며 연속 탭은 제공자 화면을 한 번만 연다")
    func signInLocksProviders() async throws {
        let store = await appearedStore()

        store.send(.signIn(.kakao))
        store.send(.signIn(.google))
        store.send(.signIn(.kakao))

        #expect(await waitUntil { store.state.progressProvider == .kakao })
        #expect(store.state.areProvidersLocked)
        #expect(await waitUntil { signIn.waitingCount == 1 })
        #expect(signIn.providers == [.kakao])
        #expect(analytics.events.map(\.name) == ["client_login_viewed", "client_login_kakaoButton_clicked"])
    }

    @Test("실패하면 잠금을 풀고 문구가 있는 실패만 보이고 기록한다")
    func failureUnlocks() async throws {
        let store = await appearedStore()
        store.send(.signIn(.google))
        #expect(await waitUntil { signIn.waitingCount == 1 })

        signIn.finish(.failure(.network))

        #expect(await waitUntil { !store.state.areProvidersLocked })
        #expect(store.state.error == .network)
        #expect(store.state.progressProvider == nil)
        let shown = analytics.events.last
        #expect(shown?.name == "client_login_oauthError_shown")
        #expect(shown?.properties == ["error_code": "Network", "provider": "google"])
    }

    @Test("사용자가 제공자 화면을 닫으면 안내와 기록 없이 잠금만 풀고 이전 실패 문구도 지운다")
    func cancelIsSilent() async throws {
        let store = await appearedStore()
        store.send(.signIn(.google))
        #expect(await waitUntil { signIn.waitingCount == 1 })
        signIn.finish(.failure(.providerFailed(provider: .google, diagnostic: nil)))
        #expect(await waitUntil { store.state.error != nil })

        store.send(.signIn(.kakao))
        // 대역 호출만 기다리면 새 로그인의 시작 Event가 반영되기 전 `state`를 읽을 수 있습니다.
        #expect(await waitUntil { signIn.waitingCount == 1 && store.state.provider == .kakao })
        #expect(store.state.error == nil)
        signIn.finish(.failure(.providerCancelled))

        #expect(await waitUntil { !store.state.areProvidersLocked })
        #expect(store.state.error == nil)
        #expect(analytics.events.filter { $0.name == "client_login_oauthError_shown" }.count == 1)
    }

    @Test("회원이 공개되면 동의 확인이 끝나 로그인 화면이 닫힐 때까지 누른 버튼의 진행 표시와 잠금을 유지한다")
    func memberKeepsProgress() async throws {
        let store = await appearedStore()
        store.send(.signIn(.kakao))
        #expect(await waitUntil { signIn.waitingCount == 1 })

        session.send(.member)
        signIn.finish(.success(.member))

        #expect(await waitUntil { store.state.session == .member && !store.state.isSigningIn })
        #expect(store.state.progressProvider == .kakao)
        #expect(store.state.areProvidersLocked)
    }

    @Test("가입 대기면 시트 아래 버튼의 진행 표시를 거두고 가입을 마쳐 회원이 되면 같은 버튼에 다시 둔다")
    func pendingSignupThenMember() async throws {
        let store = await appearedStore()
        store.send(.signIn(.google))
        #expect(await waitUntil { signIn.waitingCount == 1 })

        let pending = PendingSignup(required: [RequiredConsent(item: .terms, version: "v1")])
        signIn.finish(.success(.consentRequired(pending)))
        #expect(await waitUntil { !store.state.isSigningIn })
        #expect(store.state.progressProvider == nil)
        #expect(!store.state.areProvidersLocked)

        session.send(.member)

        #expect(await waitUntil { store.state.session == .member })
        #expect(store.state.progressProvider == .google)
        #expect(store.state.areProvidersLocked)
    }

    @Test("세션이 끝난 이유를 안내로 보이고 로그인 화면 상태가 아니면 로그인을 시작하지 않는다")
    func noticeAndBlockedSession() async throws {
        let store = await appearedStore()

        session.send(.guest(notice: .signupOutdated))
        #expect(await waitUntil { store.state.notice == .signupOutdated })

        session.send(.cleanupFailed)
        #expect(await waitUntil { store.state.session == .cleanupFailed })
        store.send(.signIn(.kakao))
        store.send(.appeared)
        // 거절은 상태를 바꾸지 않아 기다릴 조건이 없으므로 Intent가 처리될 시간을 둡니다.
        try await Task.sleep(for: .milliseconds(50))

        #expect(signIn.providers.isEmpty)
        #expect(store.state.areProvidersLocked)
        #expect(analytics.events.map(\.name) == ["client_login_viewed"])
    }

    @Test("닫기는 로그인 도중과 회원이 된 뒤에만 잠그고 실패하거나 동의를 기다리면 푼다")
    func closeLocksWhileSigningIn() async throws {
        let store = await appearedStore()
        #expect(!store.state.isCloseLocked)

        store.send(.signIn(.kakao))
        #expect(await waitUntil { signIn.waitingCount == 1 && store.state.isCloseLocked })
        signIn.finish(.failure(.network))
        #expect(await waitUntil { !store.state.isCloseLocked })

        store.send(.signIn(.kakao))
        #expect(await waitUntil { signIn.waitingCount == 1 && store.state.isCloseLocked })
        let pending = PendingSignup(required: [RequiredConsent(item: .terms, version: "v1")])
        signIn.finish(.success(.consentRequired(pending)))
        #expect(await waitUntil { !store.state.isCloseLocked })

        session.send(.member)
        #expect(await waitUntil { store.state.isCloseLocked })
    }

    @Test("종료 안내는 모두 문구가 있다")
    func noticeMessages() {
        for notice in SessionEndNotice.allCases {
            #expect(!notice.message.isEmpty)
            #expect(!notice.message.contains("_"))
        }
    }
}
