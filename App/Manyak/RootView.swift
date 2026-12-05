import ManyakAuth
import ManyakLegal
import ManyakNavigation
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
    /// 마지막으로 고른 탭입니다. 장면 단위 상태라 시스템이 앱을 종료한 뒤에는 남고 사용자가 앱 전환기에서 닫으면 지워집니다.
    @SceneStorage("main.selectedTab") private var lastSelectedTab: String?
    /// 이번 실행에서 메인 셸을 이미 보였는지입니다. 복원한 탭은 실행 직후 시작 화면에서 넘어가는 첫 셸에만 적용합니다.
    @State private var hasShownMainShell = false
    /// 동의 시트가 올라오기 시작해 다 내려갈 때까지 켜져 있습니다. 로그인 화면이 시트 뒤를 가리는 동안입니다.
    @State private var isConsentSheetOnScreen = false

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
            .consentSheet(
                services.consentStore,
                links: services.links,
                analytics: services.analytics,
                isOnScreen: $isConsentSheetOnScreen
            )
            .task {
                for await state in await services.gate.states() {
                    switch state {
                    case .guest: signedInFromLogin = true
                    case .pending, .cleanupFailed: signedInFromLogin = false
                    case .member: break
                    }
                    // 회원 세션이 끝나면 보류한 진입을 버립니다. 로그인 전에 받은 진입은 로그인 뒤 소비하도록 남깁니다.
                    if session == .member, state != .member {
                        services.entries.discard()
                    }
                    session = state
                }
            }
            .task {
                for await isSatisfied in services.consents.satisfactions() {
                    isServerConsentSatisfied = isSatisfied
                }
            }
            // 분석 사용자는 회원 세션, 필수 동의와 프로필이 모두 준비된 뒤에 연결합니다.
            // 해제는 로그아웃 정리가 기기 ID를 바꾸기 전에 합니다.
            .onChange(of: analyticsUserId, initial: true) { _, userId in
                if let userId { services.analytics.identify(userId: userId) }
            }
    }

    private var analyticsUserId: String? {
        root == .member ? services.memberProfiles.profile?.id : nil
    }

    /// 저장 세션으로 시작한 첫 셸만 마지막 탭을 복원합니다. 로그인, 로그아웃과 세션 종료 뒤의 셸은 홈에서 시작합니다.
    private var initialTab: MainTab {
        guard !hasShownMainShell, !signedInFromLogin else { return .home }
        return lastSelectedTab.flatMap(MainTab.init(rawValue:)) ?? .home
    }

    @ViewBuilder
    private var content: some View {
        switch root {
        case .startup:
            StartupScreen(showsConsentFailure: services.consentStore.state.showsStartFailure) {
                ConsentStartFailureView(store: services.consentStore)
            }
        case .login:
            LoginGraph(services: services, isUnderSheet: isConsentSheetOnScreen)
        case .member:
            MemberRoot(
                services: services,
                initialTab: initialTab,
                lastSelectedTab: $lastSelectedTab,
                onShellAppear: { hasShownMainShell = true }
            )
        case .cleanupFailed:
            CleanupFailedScreen(onRetry: { Task { await services.termination.retryCleanup() } })
        }
    }
}
