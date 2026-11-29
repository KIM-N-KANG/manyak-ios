import Testing

@testable import ManyakNavigation

@Suite("메인 셸의 탭과 스택")
struct TabNavigationTests {
    @Test("처음에는 홈 탭이 선택되고 모든 탭이 루트다")
    func startsAtHomeRoots() {
        let navigation = TabNavigation()

        #expect(navigation.selectedTab == .home)
        for tab in MainTab.allCases {
            #expect(navigation.stack(for: tab).isEmpty)
        }
        #expect(navigation.showsTabBar)
    }

    @Test("탭 순서는 홈, 채팅, 제작, 탐색, 마이다")
    func tabOrder() {
        #expect(MainTab.allCases == [.home, .chat, .studio, .explore, .my])
    }

    @Test("탭마다 스택을 따로 두고 다른 탭으로 옮겨도 쌓인 화면이 남는다")
    func keepsStacksPerTab() {
        var navigation = TabNavigation()
        navigation.setStack([.legal(.terms)], for: .home)
        navigation.setStack([.profileEdit], for: .my)

        navigation.selectedTab = .chat

        #expect(navigation.stack(for: .home) == [.legal(.terms)])
        #expect(navigation.stack(for: .my) == [.profileEdit])
        #expect(navigation.stack(for: .chat).isEmpty)
    }

    @Test("하단 탭은 선택한 탭이 루트일 때만 보인다")
    func showsTabBarOnlyAtSelectedRoot() {
        var navigation = TabNavigation()
        navigation.setStack([.legal(.privacy)], for: .home)
        #expect(!navigation.showsTabBar)

        navigation.selectedTab = .explore
        #expect(navigation.showsTabBar)

        navigation.selectedTab = .home
        navigation.setStack([], for: .home)
        #expect(navigation.showsTabBar)
    }
}
