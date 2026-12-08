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
    /// 동의 시트가 나타날 때부터 다 내려갈 때까지 켜져 있습니다. 로그인 화면이 시트 뒤를 가리는 동안입니다.
    @State private var isConsentSheetOnScreen = false
    /// 이번 실행의 스플래시가 끝났는지입니다. 콜드 스타트에 한 번만 보이고 백그라운드 복귀와 로그아웃에는 다시 보이지 않습니다.
    @State private var isSplashFinished = false

    private var root: AppRoot {
        AppRoot(
            session: session,
            signedInFromLogin: signedInFromLogin,
            isConsentSatisfied: services.consentStore.state.isSatisfied && isServerConsentSatisfied
        )
    }

    var body: some View {
        contentUnderSplash
            // 시트는 루트가 바뀌어도 같은 동의 Store를 따르도록 루트 밖에 붙입니다. 로그인 화면과 시작 화면 위에 뜹니다.
            .consentSheet(
                services.consentStore,
                links: services.links,
                analytics: services.analytics,
                isOnScreen: $isConsentSheetOnScreen
            )
            // 루트 선택과 관계없이 업데이트 안내를 띄웁니다. 권장 안내는 스플래시가 걷힌 뒤에 띄웁니다.
            .appUpdatePrompts(services.appUpdates, showsRecommendation: isSplashFinished)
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

    /// 루트 분기에 바로 덧붙이면 루트가 바뀔 때 스플래시도 새로 만들어지므로 분기 밖의 같은 층에 둡니다.
    private var contentUnderSplash: some View {
        ZStack {
            content
            if !isSplashFinished {
                LaunchSplash(isReady: isFirstScreenReady) {
                    isSplashFinished = true
                    // 그리는 도중의 마스코트 위로 시트가 올라오지 않게 스플래시가 다 걷힌 뒤에 띄웁니다.
                    services.consentStore.send(.releaseSheet)
                }
            }
        }
    }

    /// 스플래시를 걷어도 되는지입니다. 시작 화면은 세션과 동의를 확인하는 동안 스플래시 아래에 두고, 동의 시트나 동의 조회
    /// 실패처럼 사용자가 볼 것이 생기면 걷습니다.
    private var isFirstScreenReady: Bool {
        let consent = services.consentStore.state
        return root != .startup || consent.needsSheet || consent.showsStartFailure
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
