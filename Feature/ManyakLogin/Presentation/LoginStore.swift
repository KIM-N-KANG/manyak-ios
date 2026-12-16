import ManyakAnalytics
import ManyakAuth
import ManyakCommon

/// 로그인 화면이 부르는 소셜 로그인입니다. 테스트가 대역으로 바꿉니다.
protocol SocialSigningIn: Sendable {
    func signIn(with provider: AuthProvider) async throws(CancellationError) -> DomainResult<SignInOutcome>
}

extension SocialSignIn: SocialSigningIn {}

public enum LoginIntent: Sendable {
    /// 화면이 처음 보였거나 다른 화면에서 돌아왔습니다. 세션 관찰은 한 번만 시작합니다.
    case appeared
    case signIn(AuthProvider)
}

public enum LoginEvent: Sendable {
    case sessionChanged(SessionState)
    case signInStarted(AuthProvider)
    case signInFinished(DomainResult<SignInOutcome>)
}

/// 로그인 화면의 상태입니다. 세션 상태는 `SessionGate`가 정본이고 화면은 마지막 값을 비춥니다.
public struct LoginState: Equatable, Sendable {
    var session: SessionState = .pending
    /// 마지막으로 누른 제공자입니다. 가입을 마친 뒤 회원 확인을 기다리는 동안에도 그 버튼에 진행 표시를 둡니다.
    var provider: AuthProvider?
    var isSigningIn = false
    /// 마지막 로그인의 실패입니다. 사용자가 닫은 제공자 화면은 문구가 없어 남기지 않습니다.
    var error: DomainError?

    /// 직전 세션이나 가입 대기가 끝난 이유입니다.
    var notice: SessionEndNotice? {
        if case .guest(let notice) = session { notice } else { nil }
    }

    /// 진행 표시를 둘 버튼입니다. 회원이 공개된 뒤에도 서버 동의 확인이 끝나 덮개가 닫힐 때까지 유지합니다.
    var progressProvider: AuthProvider? {
        isSigningIn || session == .member ? provider : nil
    }

    /// 제공자 버튼을 함께 잠급니다. 게스트가 아니면 새 로그인을 받지 않습니다.
    var areProvidersLocked: Bool {
        guard case .guest = session else { return true }
        return isSigningIn
    }

    /// 닫기를 잠급니다. 로그인 도중에 닫으면 둘러보던 화면에서 뒤늦게 회원이 되거나 동의 시트가 올라옵니다.
    var isCloseLocked: Bool {
        isSigningIn || session == .member
    }
}

/// 로그인 화면의 Store입니다. 제공자는 같은 로그인 계약을 제공자만 달리해 부릅니다.
///
/// 로그인 성공 뒤의 이동은 루트가 세션과 동의 상태로 정하므로 이 화면은 이동하지 않습니다.
/// 가입 대기는 `SocialSignIn`이 공개하고 루트가 그 위에 동의 시트를 둡니다.
@MainActor
public final class LoginStore: MviStore<LoginIntent, LoginEvent, LoginState, Never> {
    private enum Work: Hashable {
        case session
        case signIn
    }

    private let socialSignIn: any SocialSigningIn
    private let sessionStates: @Sendable () async -> AsyncStream<SessionState>
    private let analytics: any AnalyticsTracking
    private var hasTrackedView = false

    public convenience init(signIn: SocialSignIn, gate: SessionGate, analytics: any AnalyticsTracking) {
        self.init(signIn: signIn, sessionStates: { await gate.states() }, analytics: analytics)
    }

    init(
        signIn: any SocialSigningIn,
        sessionStates: @escaping @Sendable () async -> AsyncStream<SessionState>,
        analytics: any AnalyticsTracking
    ) {
        socialSignIn = signIn
        self.sessionStates = sessionStates
        self.analytics = analytics
        super.init(initialState: LoginState())
    }

    public override func handle(_ intent: LoginIntent) async {
        switch intent {
        case .appeared:
            if !hasTrackedView {
                hasTrackedView = true
                analytics.track(.loginViewed)
            }
            let sessionStates = sessionStates
            launch(Work.session) { output throws(CancellationError) in
                for await session in await sessionStates() {
                    await output.send(.sessionChanged(session))
                }
            }
        case .signIn(let provider):
            startSignIn(provider)
        }
    }

    public override nonisolated static func reduce(_ state: LoginState, _ event: LoginEvent) -> LoginState {
        var state = state
        switch event {
        case .sessionChanged(let session):
            state.session = session
        case .signInStarted(let provider):
            state.provider = provider
            state.isSigningIn = true
            state.error = nil
        case .signInFinished(.success):
            state.isSigningIn = false
        case .signInFinished(.failure(let error)):
            state.isSigningIn = false
            state.error = error.userMessage == nil ? nil : error
        }
        return state
    }

    /// 화면의 잠금과 별개로 여기서도 막아 빠른 연속 탭이 제공자 화면을 두 번 열지 않게 합니다.
    private func startSignIn(_ provider: AuthProvider) {
        guard !state.areProvidersLocked else { return }
        let socialSignIn = socialSignIn
        let analytics = analytics
        let started = launch(Work.signIn) { output throws(CancellationError) in
            let result = try await socialSignIn.signIn(with: provider)
            if case .failure(let error) = result, error != .providerCancelled {
                analytics.track(.loginOauthErrorShown(error, provider: provider))
            }
            await output.send(.signInFinished(result))
        }
        guard started else { return }
        analytics.track(.loginProviderButtonClicked(provider))
        dispatch(.signInStarted(provider))
    }
}
