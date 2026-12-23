import Foundation
import ManyakDesignSystem
import ManyakNavigation
import Observation
import SwiftUI

/// 메인 셸의 선택 탭과 탭별 스택을 바꾸는 유일한 곳입니다.
///
/// 메인 셸이 나타날 때마다 새로 만들어 루트가 바뀌면 이전 스택과 선택 탭을 버립니다. 게스트가 회원이 될 때는 셸이 그대로라
/// 스택과 선택 탭이 남습니다. 회원 화면인지는 화면마다 판정하지 않고 새 화면을 쌓는 `push`와 `open`만 봅니다.
@MainActor
@Observable
final class AppRouter {
    private(set) var navigation: TabNavigation {
        didSet {
            guard navigation.selectedTab != oldValue.selectedTab else { return }
            entryCarried = carriedAccessory(over: oldValue)
        }
    }
    /// 탭마다 고른 동안 루트 막대에 보이던 탭 전용 버튼입니다.
    private var displayedAccessories: [MainTab: TabAccessory] = [:]
    /// 지금 탭으로 들어올 때 떠난 탭의 막대에 보이던 탭 전용 버튼입니다.
    private var entryCarried: TabAccessory?
    /// 탭마다 이탈 확인을 기다리는 화면들입니다. 하나라도 있으면 다시 누르기로 그 탭 스택을 되돌리지 않습니다.
    @ObservationIgnored private var exitBlocks: [MainTab: Set<UUID>] = [:]
    /// 탭마다 한 번 만들어 둡니다. 본문을 다시 그릴 때마다 새 값을 환경에 넣어 하위 화면을 무효화하지 않게 합니다.
    @ObservationIgnored private var navigators: [MainTab: TabNavigator] = [:]
    @ObservationIgnored private var reporters: [MainTab: ManyakExitBlockReporter] = [:]
    /// 자기 시트나 덮개를 쓰는 화면들입니다. 하나라도 있으면 셸이 안내를 띄우지 않습니다.
    private var noticeHolds: Set<UUID> = []
    /// 화면이 시트나 덮개를 쓰는지 셸에 알리는 통로입니다. 본문을 다시 그려도 같은 값을 내리도록 한 번만 만듭니다.
    @ObservationIgnored private(set) lazy var noticeHoldReporter = ManyakShellNoticeHoldReporter {
        [weak self] id, isHeld in
        guard let self, noticeHolds.contains(id) != isHeld else { return }
        if isHeld { noticeHolds.insert(id) } else { noticeHolds.remove(id) }
    }
    /// 화면을 쌓아도 되는지 묻는 곳입니다. 게스트가 회원 화면을 열려 하면 로그인 화면을 띄우고 거절합니다.
    @ObservationIgnored private let allows: @MainActor ([Route]) -> Bool

    init(selectedTab: MainTab = .home, allows: @escaping @MainActor ([Route]) -> Bool) {
        self.allows = allows
        navigation = TabNavigation(selectedTab: selectedTab)
    }

    var selectedTab: MainTab {
        navigation.selectedTab
    }

    /// 셸이 안내를 띄워도 되는지입니다.
    var allowsNotices: Bool {
        noticeHolds.isEmpty
    }

    var showsTabBar: Bool {
        navigation.showsTabBar
    }

    func stack(for tab: MainTab) -> [Route] {
        navigation.stack(for: tab)
    }

    /// 다른 탭에서 루트인 `tab`으로 들어온 횟수입니다. 탐색 탭은 이 값이 바뀔 때만 새로 섞습니다.
    func rootEntryCount(for tab: MainTab) -> Int {
        navigation.rootEntryCount(for: tab)
    }

    /// 앱의 이동이 `tab`의 루트를 연 횟수입니다. 제작 탭은 이 값이 바뀌면 목록을 바로 다시 읽습니다.
    func rootReturnCount(for tab: MainTab) -> Int {
        navigation.rootReturnCount(for: tab)
    }

    /// 고른 탭의 루트 막대에 보이는 탭 전용 버튼이 바뀌었습니다.
    func reportAccessory(_ accessory: TabAccessory?, in tab: MainTab) {
        guard displayedAccessories[tab] != accessory else { return }
        displayedAccessories[tab] = accessory
    }

    /// `tab`의 막대가 이어받아 보일 탭 전용 버튼입니다.
    ///
    /// 고른 탭은 들어올 때 떠난 탭에 보이던 버튼이고, 다른 탭은 지금 고른 탭에 보이는 버튼입니다. 숨은 탭의 막대가
    /// 미리 같은 버튼을 들고 있어야 탭을 바꾼 순간 막대가 바뀌지 않고, 들어온 뒤 이 탭의 버튼으로 변형됩니다.
    func carriedAccessory(into tab: MainTab) -> TabAccessory? {
        tab == selectedTab ? entryCarried : carriedAccessory(over: navigation)
    }

    /// 하위 화면이 덮은 탭의 막대에는 탭 전용 버튼이 없으므로 넘기지 않습니다.
    private func carriedAccessory(over navigation: TabNavigation) -> TabAccessory? {
        let tab = navigation.selectedTab
        return navigation.stack(for: tab).isEmpty ? displayedAccessories[tab] : nil
    }

    /// 탭 바에서 고른 탭입니다. 이미 선택한 탭이면 다시 누르기라 그 탭 스택을 루트로 되돌립니다.
    ///
    /// 하위 화면에서는 탭 바가 숨으므로 보통은 탭 루트의 다시 누르기라 변화가 없습니다. 이탈 확인을 기다리는 화면이
    /// 있으면 그 확인을 건너뛰지 않도록 되돌리지 않습니다.
    func select(_ tab: MainTab) {
        navigation.select(tab, keepsStack: !(exitBlocks[tab]?.isEmpty ?? true))
    }

    /// 앱이 탭을 바꿉니다. 외부 진입의 탭 목적지처럼 떠난 탭에 쌓인 화면을 그대로 둡니다.
    func switchTab(to tab: MainTab) {
        navigation.switchTab(to: tab)
    }

    /// 외부 진입의 목적지를 엽니다. 탭 목적지는 그 탭을 고르고, 화면 목적지는 지금 선택한 탭 위에 쌓습니다.
    func open(_ destination: EntryDestination) {
        if case .stack(let routes) = destination, !allows(routes) { return }
        navigation.open(destination)
    }

    /// `NavigationStack`이 바꾼 스택입니다. 시스템 뒤로 버튼과 밀어 뒤로가기가 줄인 스택이 여기로 들어옵니다.
    func setStack(_ stack: [Route], for tab: MainTab) {
        navigation.setStack(stack, for: tab)
    }

    /// `tab`의 스택 위에 쌓습니다. 맨 위가 이미 같은 목적지이면 쌓지 않습니다.
    func push(_ routes: [Route], in tab: MainTab) {
        guard allows(routes) else { return }
        navigation.push(routes, in: tab)
    }

    /// 셸이 처음 나타날 때 쌓아 둘 화면입니다. 셸을 그리는 쪽이 이미 판정했으므로 다시 묻지 않습니다.
    func restore(_ routes: [Route], in tab: MainTab) {
        navigation.push(routes, in: tab)
    }

    func replaceTop(with route: Route, in tab: MainTab) {
        navigation.replaceTop(with: route, in: tab)
    }

    /// `tab`에 쌓인 화면 하나를 같은 자리에서 바꿉니다. 그 화면이 스택에 없으면 바꾸지 않습니다.
    func replace(_ route: Route, with newRoute: Route, in tab: MainTab) {
        navigation.replace(route, with: newRoute, in: tab)
    }

    func pop(in tab: MainTab) {
        navigation.pop(in: tab)
    }

    /// `tab`에 쌓인 화면 하나를 뺍니다. 그 화면이 스택에 없으면 바꾸지 않습니다.
    func remove(_ route: Route, in tab: MainTab) {
        navigation.remove(route, in: tab)
    }

    /// 삭제나 제작 종료처럼 흐름을 마치고 목적 탭의 루트로 갑니다. 흐름이 놓인 탭에서 `flowStart`부터 위만 걷어냅니다.
    func returnToRoot(of tab: MainTab, removingFrom flowStart: Route, in flowTab: MainTab) {
        navigation.returnToRoot(of: tab, removingFrom: flowStart, in: flowTab)
    }

    /// 탭 스택 안 화면에 넘기는 이동 콜백입니다. 그 화면이 놓인 탭에 묶여 있습니다.
    func navigator(for tab: MainTab) -> TabNavigator {
        if let navigator = navigators[tab] { return navigator }
        let navigator = TabNavigator(
            push: { [weak self] in self?.push([$0], in: tab) },
            pushRoutes: { [weak self] in self?.push($0, in: tab) },
            replaceTop: { [weak self] in self?.replaceTop(with: $0, in: tab) },
            replace: { [weak self] in self?.replace($0, with: $1, in: tab) },
            pop: { [weak self] in self?.pop(in: tab) },
            remove: { [weak self] in self?.remove($0, in: tab) },
            switchTab: { [weak self] in self?.switchTab(to: $0) },
            returnToRoot: { [weak self] in self?.returnToRoot(of: $0, removingFrom: $1, in: tab) }
        )
        navigators[tab] = navigator
        return navigator
    }

    /// 탭 스택 안 화면이 이탈 확인을 기다리는지 셸에 알리는 통로입니다.
    func exitBlockReporter(for tab: MainTab) -> ManyakExitBlockReporter {
        if let reporter = reporters[tab] { return reporter }
        let reporter = ManyakExitBlockReporter { [weak self] id, isBlocked in
            guard let self else { return }
            if isBlocked {
                exitBlocks[tab, default: []].insert(id)
            } else {
                exitBlocks[tab]?.remove(id)
            }
        }
        reporters[tab] = reporter
        return reporter
    }

    var selection: Binding<MainTab> {
        Binding(get: { self.selectedTab }, set: { self.select($0) })
    }

    func stackBinding(for tab: MainTab) -> Binding<[Route]> {
        Binding(get: { self.stack(for: tab) }, set: { self.setStack($0, for: tab) })
    }
}

/// 기능 화면이 받는 이동 콜백 묶음입니다. 기능 화면은 이 값만 부르고 스택을 직접 바꾸지 않습니다.
///
/// 기능 화면의 생성자에는 필요한 콜백만 꺼내 넘깁니다(예: `onOpenStory: { navigator.push(.storyDetail(storyId: $0)) }`).
struct TabNavigator {
    let push: (Route) -> Void
    /// 여러 화면을 한 번에 쌓습니다. 카드로 연 추가 정보 초안처럼 아래 단계 화면을 함께 둘 때 씁니다.
    let pushRoutes: ([Route]) -> Void
    /// 맨 위 화면을 바꿉니다. 간편 제작 키워드에서 스토리라인으로 넘어갈 때 씁니다.
    let replaceTop: (Route) -> Void
    /// 쌓인 화면 하나를 같은 자리에서 바꿉니다. 응답을 기다린 뒤 바꾸는 채팅방 교체에 씁니다.
    let replace: (_ route: Route, _ newRoute: Route) -> Void
    let pop: () -> Void
    /// 쌓인 화면 하나를 뺍니다. 응답을 기다린 뒤 그 화면을 닫는 작성자 차단에 씁니다.
    let remove: (Route) -> Void
    let switchTab: (MainTab) -> Void
    let returnToRoot: (_ tab: MainTab, _ flowStart: Route) -> Void
}
