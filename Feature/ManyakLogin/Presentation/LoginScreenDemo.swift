#if DEBUG
    import ManyakAnalytics
    import ManyakAuth
    import ManyakCommon
    import ManyakDesignSystem
    import SwiftUI

    /// 로그인 화면 확인용 화면입니다. 제공자와 서버 없이 정해 둔 결과를 `delay` 뒤 돌려줍니다.
    /// 화면을 누를 도구가 없는 검사를 위해 `signsInWith`를 주면 보이자마자 그 제공자로 로그인을 시작합니다.
    /// 출시 빌드에는 들어가지 않습니다.
    public struct LoginScreenDemo: View {
        @State private var store: LoginStore
        private let signupReward: Int?
        private let signsInWith: AuthProvider?
        private let isUnderSheet: Bool

        public init(
            notice: SessionEndNotice? = .reauthenticationRequired,
            result: DomainResult<SignInOutcome> = .failure(.network),
            delay: Duration = .seconds(2),
            signupReward: Int? = 1000,
            signsInWith: AuthProvider? = nil,
            isUnderSheet: Bool = false
        ) {
            let session = DemoSession(initial: .guest(notice: notice))
            _store = State(
                wrappedValue: LoginStore(
                    signIn: DemoSignIn(result: result, delay: delay, session: session),
                    sessionStates: { session.states },
                    analytics: DemoAnalytics()
                )
            )
            self.signupReward = signupReward
            self.signsInWith = signsInWith
            self.isUnderSheet = isUnderSheet
        }

        public var body: some View {
            NavigationStack {
                LoginScreen(
                    store: store,
                    signupReward: signupReward,
                    isUnderSheet: isUnderSheet,
                    onClose: {},
                    onOpenLegalDocument: { _ in }
                )
            }
            .task {
                guard let signsInWith else { return }
                // 세션 관찰의 첫 값이 닿기 전에는 로그인을 받지 않으므로 잠시 기다립니다.
                try? await Task.sleep(for: .milliseconds(500))
                store.send(.signIn(signsInWith))
            }
        }
    }

    private final class DemoSession: Sendable {
        let states: AsyncStream<SessionState>
        private let continuation: AsyncStream<SessionState>.Continuation

        init(initial: SessionState) {
            (states, continuation) = AsyncStream.makeStream(of: SessionState.self)
            continuation.yield(initial)
        }

        func publish(_ state: SessionState) {
            continuation.yield(state)
        }
    }

    private struct DemoSignIn: SocialSigningIn {
        let result: DomainResult<SignInOutcome>
        let delay: Duration
        let session: DemoSession

        func signIn(with provider: AuthProvider) async throws(CancellationError) -> DomainResult<SignInOutcome> {
            do {
                try await Task.sleep(for: delay)
            } catch {
                throw CancellationError()
            }
            if case .success(.member) = result {
                session.publish(.member)
            }
            return result
        }
    }

    private struct DemoAnalytics: AnalyticsTracking {
        func track(_ event: AnalyticsEvent) {}
    }

    #Preview("기본") {
        LoginContent(
            state: LoginState(session: .guest(notice: nil)),
            signupReward: 1000,
            onSignIn: { _ in },
            onOpenLegalDocument: { _ in }
        )
        .manyakTheme()
        .preferredColorScheme(.dark)
    }

    #Preview("진행 중과 안내") {
        LoginContent(
            state: LoginState(
                session: .guest(notice: .signupExpired),
                provider: .kakao,
                isSigningIn: true,
                error: .network
            ),
            signupReward: nil,
            onSignIn: { _ in },
            onOpenLegalDocument: { _ in }
        )
        .manyakTheme()
        .preferredColorScheme(.dark)
    }
#endif
