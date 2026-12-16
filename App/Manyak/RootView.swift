import ManyakAuth
import ManyakLegal
import ManyakNavigation
import SwiftUI

struct RootView: View {
    let services: AppServices
    /// 마지막으로 고른 탭입니다. 장면 단위 상태라 시스템이 앱을 종료한 뒤에는 남고 사용자가 앱 전환기에서 닫으면 지워집니다.
    @SceneStorage("main.selectedTab") private var lastSelectedTab: String?
    /// 이번 실행에서 메인 셸을 이미 보였는지입니다. 복원한 탭은 실행 직후 시작 화면에서 넘어가는 첫 셸에만 적용합니다.
    @State private var hasShownMainShell = false
    /// 동의 시트가 나타날 때부터 다 내려갈 때까지 켜져 있습니다. 로그인 화면이 시트 뒤를 가리는 동안입니다.
    @State private var isConsentSheetOnScreen = false
    /// 이번 실행의 스플래시가 끝났는지입니다. 콜드 스타트에 한 번만 보이고 백그라운드 복귀와 로그아웃에는 다시 보이지 않습니다.
    @State private var isSplashFinished = false

    private var access: MemberAccess {
        services.access
    }

    var body: some View {
        contentUnderSplash
            // 루트가 바뀌어도 같은 동의 Store를 따르도록 루트 분기 밖에 붙입니다. 시작 화면 위에 뜨는 시트이고,
            // 로그인 덮개가 떠 있는 동안에는 덮개가 대신 띄웁니다.
            .consentSheet(
                services.consentStore,
                links: services.links,
                analytics: services.analytics,
                isHosting: !access.isLoginShown,
                isOnScreen: $isConsentSheetOnScreen
            )
            .fullScreenCover(item: loginItem, onDismiss: loginDismissed) { _ in
                LoginGraph(
                    services: services,
                    isUnderSheet: isConsentSheetOnScreen,
                    onClose: closeLogin
                )
                .consentSheet(
                    services.consentStore,
                    links: services.links,
                    analytics: services.analytics,
                    isHosting: access.loginRequest != nil,
                    isOnScreen: $isConsentSheetOnScreen
                )
                .onAppear { access.loginAppeared() }
            }
            // 동의 시트가 다 내려간 뒤에 로그인 화면을 닫습니다. 함께 닫으면 시트가 덮개와 겹쳐 내려갑니다.
            .onChange(of: access.isMember && !isConsentSheetOnScreen) { _, isReady in
                if isReady { access.finishLogin() }
            }
            // 루트 선택과 관계없이 업데이트 안내를 띄웁니다. 권장 안내는 스플래시가 걷힌 뒤에 띄웁니다.
            .appUpdatePrompts(services.appUpdates, showsRecommendation: isSplashFinished)
            .task {
                for await state in await services.gate.states() {
                    // 회원 세션이 끝나면 보류한 진입을 버립니다. 로그인 전에 받은 진입은 남깁니다.
                    if access.session == .member, state != .member {
                        services.entries.discard()
                    }
                    access.sessionChanged(state)
                }
            }
            .task {
                for await isSatisfied in services.consents.satisfactions() {
                    access.serverConsentChanged(isSatisfied)
                }
            }
            .task {
                for await effect in services.consentStore.effects() {
                    switch effect {
                    case .signupDeclined: access.discardContinuation()
                    }
                }
            }
            // 분석 사용자는 회원 세션, 필수 동의와 프로필이 모두 준비된 뒤에 연결합니다.
            // 해제는 로그아웃 정리가 기기 ID를 바꾸기 전에 합니다.
            .onChange(of: analyticsUserId, initial: true) { _, userId in
                if let userId { services.analytics.identify(userId: userId) }
            }
    }

    /// 스플래시가 그리는 도중에는 덮개를 올리지 않습니다. 닫기는 덮개 안의 X와 로그인 완료가 `MemberAccess`로만 합니다.
    private var loginItem: Binding<LoginRequest?> {
        Binding(get: { isSplashFinished ? access.loginRequest : nil }, set: { _ in })
    }

    /// 동의 시트가 막 필요해졌으면 닫지 않습니다. 닫으면 가입 대기가 남아 둘러보던 화면 위로 동의 시트가 올라옵니다.
    private func closeLogin() {
        guard !services.consentStore.state.needsSheet else { return }
        access.closeLogin()
    }

    private func loginDismissed() {
        // 세션이 끝나 덮개가 동의 시트와 함께 내려가면 시트의 내려감 알림이 오지 않습니다.
        isConsentSheetOnScreen = false
        access.loginDismissed()
        // 세션이 끝난 이유는 한 번만 보입니다. 닫힌 로그인 화면을 이어 또 띄우는 중이면 그 화면이 보인 뒤 지웁니다.
        guard access.loginRequest == nil else { return }
        Task { await services.gate.acknowledgeNotice() }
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
        return access.root != .startup || consent.needsSheet || consent.showsStartFailure
    }

    private var analyticsUserId: String? {
        access.isMember ? services.memberProfiles.profile?.id : nil
    }

    /// 저장 세션으로 시작한 첫 셸만 마지막 탭을 복원합니다. 게스트의 시작과 세션 종료 뒤의 셸은 홈에서 시작합니다.
    private var initialTab: MainTab {
        guard !hasShownMainShell, access.isMember else { return .home }
        return lastSelectedTab.flatMap(MainTab.init(rawValue:)) ?? .home
    }

    @ViewBuilder
    private var content: some View {
        switch access.root {
        case .startup:
            StartupScreen(showsConsentFailure: services.consentStore.state.showsStartFailure) {
                ConsentStartFailureView(store: services.consentStore)
            }
        case .main:
            MainRoot(
                services: services,
                initialTab: initialTab,
                lastSelectedTab: $lastSelectedTab,
                onShellAppear: { hasShownMainShell = true }
            )
            // 앞 회원의 스택과 시트를 다음 게스트에게 남기지 않게 세션이 끝날 때마다 새로 만듭니다. 게스트가 회원이 될 때는
            // 바뀌지 않아 보던 탭과 화면이 남습니다.
            .id(access.endedSessions)
        case .cleanupFailed:
            CleanupFailedScreen(onRetry: { Task { await services.termination.retryCleanup() } })
        }
    }
}
