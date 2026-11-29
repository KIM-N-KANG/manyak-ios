import ManyakDesignSystem
import ManyakNavigation
import SwiftUI

/// 동의를 마친 회원의 루트입니다. 홈, 채팅, 제작, 탐색, 마이 다섯 탭마다 화면 스택을 따로 둡니다.
struct MainShell: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakToast) private var toast

    let services: AppServices
    @State private var router: AppRouter
    @State private var windowBottomInset: CGFloat = 0
    @State private var tabRootBottomInset: CGFloat = 0
    @State private var isKeyboardVisible = false

    init(services: AppServices, selectedTab: MainTab = .home) {
        self.services = services
        _router = State(initialValue: AppRouter(selectedTab: selectedTab))
    }

    var body: some View {
        TabView(selection: router.selection) {
            ForEach(MainTab.allCases, id: \.self) { tab in
                Tab(value: tab) {
                    TabStack(tab: tab, router: router, services: services)
                        .onGeometryChange(for: CGFloat.self, of: \.safeAreaInsets.bottom) { inset in
                            if tab == router.selectedTab { tabRootBottomInset = inset }
                        }
                } label: {
                    TabLabel(tab: tab, isSelected: router.selectedTab == tab)
                }
            }
        }
        // 탭 바 선택만 글자 색이고 나머지 시스템 강조색은 앱 루트의 textBrand를 따릅니다.
        .tint(theme.colors.text)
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
        .onDisappear { toast?.bottomObstruction = 0 }
    }

    /// 탭 바가 보이는 동안 토스트를 탭 바 위로 올립니다. 키보드가 열리면 토스트 창이 키보드를 피하지 않으므로 올리지 않습니다.
    private var toastObstruction: CGFloat {
        guard router.showsTabBar, !isKeyboardVisible else { return 0 }
        return max(0, tabRootBottomInset - windowBottomInset)
    }
}

/// 탭 하나의 화면 스택입니다. 루트 화면과 쌓는 화면은 조립 지점(`TabRootScreen`, `RouteScreen`)이 고릅니다.
private struct TabStack: View {
    let tab: MainTab
    let router: AppRouter
    let services: AppServices

    var body: some View {
        NavigationStack(path: router.stackBinding(for: tab)) {
            TabRootScreen(tab: tab, services: services, navigate: router.push)
                .navigationDestination(for: Route.self) { route in
                    RouteScreen(route: route, services: services, navigate: router.push)
                }
        }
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
