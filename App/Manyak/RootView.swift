import ManyakAuth
import ManyakLegal
import SwiftUI

/// 세션과 동의 상태로 고르는 루트 화면입니다. 루트가 바뀌면 이전 루트의 화면, 스택과 시트를 버리고 전환 없이 바꿉니다.
enum AppRoot: Equatable {
    /// 세션 판정 중이거나 종료 정리 중, 또는 저장 세션의 동의를 확인하는 중입니다.
    case startup
    /// 로그인 화면입니다. 새 로그인 뒤 동의를 확인하는 동안에도 진행 표시를 둔 채 머뭅니다.
    case login
    /// 서버 동의와 동의 Store가 모두 완료를 확인한 회원입니다.
    case member
    case cleanupFailed

    init(session: SessionState, signedInFromLogin: Bool, isConsentSatisfied: Bool) {
        switch session {
        case .pending: self = .startup
        case .guest: self = .login
        case .cleanupFailed: self = .cleanupFailed
        case .member where isConsentSatisfied: self = .member
        case .member: self = signedInFromLogin ? .login : .startup
        }
    }
}

struct RootView: View {
    let services: AppServices
    @State private var session = SessionState.pending
    /// 회원이 되기 직전의 세션이 로그인 화면이었는지입니다. 저장 세션으로 시작한 회원은 시작 화면에서 동의를 확인합니다.
    @State private var signedInFromLogin = false
    @State private var isServerConsentSatisfied = false

    private var root: AppRoot {
        AppRoot(
            session: session,
            signedInFromLogin: signedInFromLogin,
            isConsentSatisfied: services.consentStore.state.isSatisfied && isServerConsentSatisfied
        )
    }

    var body: some View {
        content
            // 시트는 루트가 바뀌어도 같은 동의 Store를 따르도록 루트 밖에 붙입니다. 로그인 화면과 시작 화면 위에 뜹니다.
            .consentSheet(services.consentStore, links: services.links, analytics: services.analytics)
            .task {
                for await state in await services.gate.states() {
                    switch state {
                    case .guest: signedInFromLogin = true
                    case .pending, .cleanupFailed: signedInFromLogin = false
                    case .member: break
                    }
                    session = state
                }
            }
            .task {
                for await isSatisfied in services.consents.satisfactions() {
                    isServerConsentSatisfied = isSatisfied
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        switch root {
        case .startup:
            StartupScreen(showsConsentFailure: services.consentStore.state.showsStartFailure) {
                ConsentStartFailureView(store: services.consentStore)
            }
        case .login:
            LoginGraph(services: services, isUnderSheet: services.consentStore.state.isSheetPresented)
        case .member:
            MemberPlaceholderScreen(onSignOut: { Task { await services.termination.signOut() } })
        case .cleanupFailed:
            CleanupFailedScreen(onRetry: { Task { await services.termination.retryCleanup() } })
        }
    }
}
