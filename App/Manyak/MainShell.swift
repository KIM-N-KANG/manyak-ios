import ManyakDesignSystem
import ManyakMy
import ManyakNavigation
import ManyakNotification
import SwiftUI

/// 동의를 마친 회원의 루트입니다. 홈, 채팅, 제작, 탐색, 마이 다섯 탭마다 화면 스택을 따로 둡니다.
struct MainShell: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakToast) private var toast
    @Environment(\.scenePhase) private var scenePhase

    let services: AppServices
    /// 선택 탭을 적는 장면 단위 상태입니다. 루트가 시스템 종료 뒤 이 값으로 탭을 복원합니다.
    @Binding var lastSelectedTab: String?
    @State private var router: AppRouter
    @State private var windowBottomInset: CGFloat = 0
    /// 탭마다 잽니다. 앱이 루트 상태인 다른 탭을 고르면 그 탭의 값이 바뀌지 않아 콜백이 오지 않기 때문입니다.
    @State private var tabRootBottomInsets: [MainTab: CGFloat] = [:]
    @State private var isKeyboardVisible = false
    /// 외부 진입을 소비한 횟수입니다. 시트나 덮개를 띄운 화면이 이 값의 변화로 이탈 확인 없이 닫습니다.
    @State private var entryArrivals = 0
    /// 외부 진입이 시트를 잠시 닫아도 진행 중인 등록과 입력이 남도록 시트 밖에서 셸 수명 동안 잡아 둡니다.
    @State private var inviteOnboardingStore: InviteOnboardingStore?

    init(
        services: AppServices,
        selectedTab: MainTab = .home,
        initialStack: [Route] = [],
        lastSelectedTab: Binding<String?> = .constant(nil)
    ) {
        self.services = services
        _lastSelectedTab = lastSelectedTab
        let router = AppRouter(selectedTab: selectedTab)
        router.push(initialStack, in: selectedTab)
        _router = State(initialValue: router)
    }

    var body: some View {
        // 시트 조건을 본문에서 읽어야 권한 응답이나 대기 표시가 바뀔 때 본문이 다시 그려져 시트가 뜹니다.
        let presentsInviteOnboarding = presentsInviteOnboarding
        let consent = services.marketingConsent
        let presentsMarketingConsent = consent.sheet != .hidden
        TabView(selection: router.selection) {
            ForEach(MainTab.allCases, id: \.self) { tab in
                Tab(value: tab) {
                    TabStack(tab: tab, router: router, services: services)
                        // 탭 바의 선택 색이 탭 내용으로 내려가지 않게 시스템 강조색을 다시 textBrand로 둡니다.
                        .tint(theme.colors.textBrand)
                        .onGeometryChange(for: CGFloat.self, of: \.safeAreaInsets.bottom) { inset in
                            tabRootBottomInsets[tab] = inset
                        }
                } label: {
                    TabLabel(tab: tab, isSelected: router.selectedTab == tab)
                }
            }
        }
        // 탭 바 선택은 글자 색입니다. 탭 내용은 위에서 textBrand로 되돌립니다.
        .tint(theme.colors.text)
        .environment(\.manyakExternalEntryArrivals, entryArrivals)
        .background {
            // 초대 안내와 다른 뷰에 붙여 두 시트 수정자가 서로 막지 않게 합니다. 둘은 동시에 뜨지 않습니다.
            Color.clear
                .sheet(isPresented: Binding(get: { presentsMarketingConsent }, set: { if !$0 { consent.decline() } })) {
                    MarketingConsentSheet(
                        isSubmitting: consent.sheet == .submitting,
                        onAccept: { Task { await consent.accept() } },
                        onDecline: { consent.decline() }
                    )
                }
        }
        .consentNoticeAlert(consent.notice) {
            Task {
                if await consent.dismissNotice() {
                    toast?.show(MarketingConsentFlow.deviceOffHint, length: .long)
                }
            }
        }
        // 알림 권한 응답이 끝난 뒤 필수 동의 시트의 광고성 알림 답을 저장 경로에 넘기고 비웁니다.
        .onChange(of: ConsentAnswerHandoff(state: services), initial: true) { _, handoff in
            guard handoff.isPermissionSettled, let answer = handoff.answer else { return }
            services.consentStore.send(.marketingAnswerConsumed)
            Task { await consent.answerFromConsentSheet(answer) }
        }
        // 권한, 필수 동의 답과 초대 안내가 끝난 뒤에만 광고 재질문을 판정합니다.
        .onChange(of: isReadyForReask, initial: true) { _, ready in
            if ready { Task { await consent.prepareReask() } }
        }
        .sheet(isPresented: Binding(get: { presentsInviteOnboarding }, set: { _ in })) {
            if let store = inviteOnboardingStore {
                // 닫기와 등록은 대기 표시를 지우므로 시트가 따라 닫힙니다.
                InviteOnboardingSheet(store: store, onClose: {})
            }
        }
        .onChange(of: services.inviteOnboarding.isPending, initial: true) { _, isPending in
            guard isPending, inviteOnboardingStore == nil else { return }
            inviteOnboardingStore = InviteOnboardingStore(
                api: InviteAPI(client: services.authorizedClient),
                onboarding: services.inviteOnboarding,
                profiles: services.memberProfiles,
                policy: services.creditPolicy,
                analytics: services.analytics
            )
        }
        // 실행에서 회원 화면이 처음 나타날 때만 묻습니다. 답할 때까지 초대 안내를 띄우지 않습니다.
        .task { await services.notificationPermission.run() }
        // 셸은 회원 세션과 필수 동의가 준비된 뒤에만 나타납니다.
        .task { services.pushRegistrar.open() }
        // 동의가 철회돼 루트가 바뀌어도 세션은 회원으로 남으므로 셸이 사라질 때 닫습니다. 서버는 동의 전 등록을 거절합니다.
        .onDisappear {
            services.pushRegistrar.close()
            services.noticeUnread.reset()
            services.notificationUnread.reset()
            // 동의 철회로 셸이 사라지면 세션은 회원이어도 재질문을 처음부터 다시 판정합니다.
            services.marketingConsent.reset()
        }
        // 새 공지 배지는 셸이 처음 나타날 때, 하위 화면에서 탭 루트로 돌아올 때와 포그라운드 복귀 때 다시 읽습니다.
        // 탭 루트 사이 전환은 계기가 아닙니다.
        .task { refreshBadges() }
        .onChange(of: router.stack(for: router.selectedTab).isEmpty) { wasRoot, isRoot in
            if isRoot, !wasRoot { refreshBadges() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refreshBadges() }
        }
        .task {
            // 셸은 회원 확인과 필수 동의 뒤에만 나타나므로 이전 회원의 표시가 이미 지워진 뒤입니다.
            services.inviteOnboarding.reload()
            // 체험 잔여는 회원 세션과 필수 동의가 준비될 때 읽습니다. 셸은 그 뒤에만 나타납니다.
            async let trials: Void? = try? services.trials.refresh()
            // 외부 진입의 소비 조건인 프로필 도착과 푸시 수신자 비교에 쓸 회원 정보를 셸이 나타날 때 읽습니다.
            _ = try? await services.memberProfiles.refresh()
            _ = await trials
        }
        // 프로필을 읽지 못해 진입이 남아 있으면 앱이 다시 앞으로 올 때 다시 읽어 소비 계기를 만듭니다.
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active, services.entries.pending != nil, services.memberProfiles.profile == nil else {
                return
            }
            Task { _ = try? await services.memberProfiles.refresh() }
        }
        .onChange(
            of: EntryReadiness(entry: services.entries.pending, memberId: services.memberProfiles.profile?.id),
            initial: true
        ) {
            consumeExternalEntry()
        }
        .onGeometryChange(for: CGFloat.self, of: \.safeAreaInsets.bottom) { windowBottomInset = $0 }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            isKeyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            isKeyboardVisible = false
        }
        .onChange(of: toastObstruction, initial: true) { _, obstruction in
            toast?.bottomObstruction = obstruction
        }
        .onChange(of: router.selectedTab, initial: true) { _, tab in
            lastSelectedTab = tab.rawValue
        }
        .onDisappear { toast?.bottomObstruction = 0 }
    }

    /// 보류한 외부 진입을 엽니다. 메인 셸이 보이고 회원 프로필이 도착한 뒤에만 소비하고 칸을 비웁니다.
    ///
    /// 화면 목적지는 지금 선택한 탭(복원한 탭 포함) 위에 쌓고 탭 목적지는 그 탭을 고릅니다. 열기 전에 열린 시트와 덮개를
    /// 닫도록 알립니다. 가입 온보딩 동안은 셸이 없어 보류가 유지되고, 마친 뒤 완료 계기의 탭과 스택 위에서 소비합니다.
    private func consumeExternalEntry() {
        guard services.entries.pending != nil, let memberId = services.memberProfiles.profile?.id,
            let entry = services.entries.take()
        else { return }
        entryArrivals += 1
        router.open(entry.destination(currentMemberId: memberId))
    }

    /// 새 공지 배지와 헤더 종의 안 읽은 알림 수를 다시 읽습니다.
    private func refreshBadges() {
        services.noticeUnread.refresh()
        services.notificationUnread.refresh()
    }

    /// 가입 뒤 초대 코드 안내는 홈 탭 루트에서만 띄웁니다. 다른 탭이나 하위 화면에서는 홈 루트로 돌아올 때까지 미룹니다.
    /// 알림 권한 단계가 끝난 뒤에만 띄웁니다. 홈 루트가 자기 시트를 갖게 되면 그 동안에도 띄우지 않도록 조건을 더합니다.
    private var presentsInviteOnboarding: Bool {
        services.notificationPermission.isSettled && services.consentStore.state.marketingAnswer == nil
            && !services.marketingConsent.isBusy && services.inviteOnboarding.isPending
            && router.selectedTab == .home && router.stack(for: .home).isEmpty
    }

    private var isReadyForReask: Bool {
        services.notificationPermission.isSettled && services.consentStore.state.marketingAnswer == nil
            && !services.marketingConsent.isBusy && !services.inviteOnboarding.isPending
    }

    /// 탭 바가 보이는 동안 토스트를 탭 바 위로 올립니다. 키보드가 열리면 토스트 창이 키보드를 피하지 않으므로 올리지 않습니다.
    private var toastObstruction: CGFloat {
        guard router.showsTabBar, !isKeyboardVisible else { return 0 }
        return max(0, (tabRootBottomInsets[router.selectedTab] ?? 0) - windowBottomInset)
    }
}

/// 탭 하나의 화면 스택입니다. 루트 화면과 쌓는 화면은 조립 지점(`TabRootScreen`, `RouteScreen`)이 고릅니다.
private struct TabStack: View {
    let tab: MainTab
    let router: AppRouter
    let services: AppServices

    var body: some View {
        let navigator = router.navigator(for: tab)
        NavigationStack(path: router.stackBinding(for: tab)) {
            TabRootScreen(
                tab: tab,
                services: services,
                navigator: navigator,
                rootEntry: router.rootEntryCount(for: tab),
                rootReturn: router.rootReturnCount(for: tab)
            )
            .navigationDestination(for: Route.self) { route in
                RouteScreen(route: route, services: services, navigator: navigator)
            }
        }
        .environment(\.manyakExitBlockReporter, router.exitBlockReporter(for: tab))
        // 화면마다 판정하지 않고 탭 스택에 하나라도 쌓이면 숨깁니다.
        .toolbar(MainTab.showsTabBar(over: router.stack(for: tab)) ? .visible : .hidden, for: .tabBar)
    }
}

/// 선택은 filled 아이콘, 비선택은 outline 아이콘입니다. 아이콘과 라벨을 한 조작으로 낭독합니다.
private struct TabLabel: View {
    let tab: MainTab
    let isSelected: Bool

    var body: some View {
        Label {
            Text(tab.title)
        } icon: {
            Image(isSelected ? tab.selectedIcon : tab.icon)
        }
    }
}

extension MainTab {
    var title: LocalizedStringResource {
        switch self {
        case .home: "main_tab_home"
        case .chat: "main_tab_chat"
        case .studio: "main_tab_studio"
        case .explore: "main_tab_explore"
        case .my: "main_tab_my"
        }
    }

    fileprivate var icon: ManyakIcon {
        switch self {
        case .home: .navHomeOutline
        case .chat: .navChatOutline
        case .studio: .navStudioOutline
        case .explore: .navExploreOutline
        case .my: .navMyOutline
        }
    }

    fileprivate var selectedIcon: ManyakIcon {
        switch self {
        case .home: .navHomeFilled
        case .chat: .navChatFilled
        case .studio: .navStudioFilled
        case .explore: .navExploreFilled
        case .my: .navMyFilled
        }
    }
}

/// 외부 진입을 소비할 수 있는지 다시 볼 때입니다. 새 진입이 오거나 회원 프로필이 도착하면 바뀝니다.
private struct EntryReadiness: Equatable {
    let entry: ExternalEntry?
    let memberId: String?
}

/// 필수 동의 시트의 광고성 알림 답을 넘길 때입니다. 권한 단계가 끝나거나 답이 생기면 바뀝니다.
private struct ConsentAnswerHandoff: Equatable {
    let isPermissionSettled: Bool
    let answer: Bool?

    @MainActor
    init(state services: AppServices) {
        isPermissionSettled = services.notificationPermission.isSettled
        answer = services.consentStore.state.marketingAnswer
    }
}
