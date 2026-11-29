import ManyakNavigation
import Observation
import SwiftUI

/// 메인 셸의 선택 탭과 탭별 스택을 바꾸는 유일한 곳입니다.
///
/// 메인 셸이 나타날 때마다 새로 만들어 루트가 바뀌면 이전 스택과 선택 탭을 버립니다.
@MainActor
@Observable
final class AppRouter {
    private(set) var navigation: TabNavigation

    init(selectedTab: MainTab = .home) {
        navigation = TabNavigation(selectedTab: selectedTab)
    }

    var selectedTab: MainTab {
        navigation.selectedTab
    }

    var showsTabBar: Bool {
        navigation.showsTabBar
    }

    func stack(for tab: MainTab) -> [Route] {
        navigation.stack(for: tab)
    }

    /// 탭 바에서 고른 탭입니다. 탭 바는 탭 루트에서만 보이므로 쌓인 화면이 있는 탭을 떠나는 일은 앱이 탭을 바꿀 때뿐입니다.
    func select(_ tab: MainTab) {
        navigation.selectedTab = tab
    }

    /// `NavigationStack`이 바꾼 스택입니다. 시스템 뒤로 버튼과 밀어 뒤로가기가 줄인 스택이 여기로 들어옵니다.
    func setStack(_ stack: [Route], for tab: MainTab) {
        navigation.setStack(stack, for: tab)
    }

    /// 기능 화면의 이동 콜백이 부릅니다. 현재 선택한 탭의 스택 위에 쌓습니다.
    func push(_ route: Route) {
        var stack = navigation.stack(for: navigation.selectedTab)
        stack.append(route)
        navigation.setStack(stack, for: navigation.selectedTab)
    }

    var selection: Binding<MainTab> {
        Binding(get: { self.selectedTab }, set: { self.select($0) })
    }

    func stackBinding(for tab: MainTab) -> Binding<[Route]> {
        Binding(get: { self.stack(for: tab) }, set: { self.setStack($0, for: tab) })
    }
}
