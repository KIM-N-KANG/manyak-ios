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

    @Test("쌓을 때 스택 맨 위와 같은 목적지는 다시 쌓지 않는다")
    func skipsSameTopDestination() {
        var navigation = TabNavigation()
        navigation.push([.storyDetail(storyId: "a")], in: .home)
        navigation.push([.storyDetail(storyId: "a")], in: .home)
        #expect(navigation.stack(for: .home) == [.storyDetail(storyId: "a")])

        navigation.push([.storyDetail(storyId: "b")], in: .home)
        #expect(navigation.stack(for: .home) == [.storyDetail(storyId: "a"), .storyDetail(storyId: "b")])
    }

    @Test("공지 목록이 맨 위이면 공지 상세 진입은 상세만 더 쌓고 상세가 맨 위이면 쌓지 않는다")
    func pushesOnlyMissingPartOfDestination() {
        var navigation = TabNavigation()
        navigation.push([.noticeList], in: .home)
        navigation.push([.noticeList, .noticeDetail(noticeId: "n")], in: .home)
        #expect(navigation.stack(for: .home) == [.noticeList, .noticeDetail(noticeId: "n")])

        navigation.push([.noticeList, .noticeDetail(noticeId: "n")], in: .home)
        #expect(navigation.stack(for: .home) == [.noticeList, .noticeDetail(noticeId: "n")])
    }

    @Test("이동은 요청한 탭에 쌓고 선택한 탭은 바꾸지 않는다")
    func pushesIntoRequestingTab() {
        var navigation = TabNavigation()
        navigation.select(.chat)
        navigation.push([.profileEdit], in: .my)

        #expect(navigation.selectedTab == .chat)
        #expect(navigation.stack(for: .my) == [.profileEdit])
        #expect(navigation.stack(for: .chat).isEmpty)
    }

    @Test("한 화면 돌아가고 탭 루트에서는 변화가 없다")
    func popsOneScreen() {
        var navigation = TabNavigation()
        navigation.push([.noticeList, .noticeDetail(noticeId: "n")], in: .home)
        navigation.pop(in: .home)
        #expect(navigation.stack(for: .home) == [.noticeList])
        navigation.pop(in: .home)
        navigation.pop(in: .home)
        #expect(navigation.stack(for: .home).isEmpty)
    }

    @Test("화면을 지정해 빼면 위에 쌓인 화면은 남고 이미 떠났으면 변화가 없다")
    func removesOneScreen() {
        var navigation = TabNavigation()
        navigation.push([.storyDetail(storyId: "s"), .noticeList], in: .home)
        navigation.remove(.storyDetail(storyId: "s"), in: .home)
        #expect(navigation.stack(for: .home) == [.noticeList])
        navigation.remove(.storyDetail(storyId: "s"), in: .home)
        #expect(navigation.stack(for: .home) == [.noticeList])
    }

    @Test("선택한 탭을 다시 누르면 그 탭 스택을 루트로 되돌리고 루트에서는 변화가 없다")
    func reselectPopsToRoot() {
        var navigation = TabNavigation()
        navigation.select(.home)
        #expect(navigation == TabNavigation())

        navigation.push([.legal(.terms)], in: .home)
        navigation.select(.home)
        #expect(navigation.stack(for: .home).isEmpty)
        #expect(navigation.selectedTab == .home)
    }

    @Test("이탈 확인을 기다리는 화면이 있으면 다시 눌러도 스택을 되돌리지 않는다")
    func reselectKeepsGuardedStack() {
        var navigation = TabNavigation()
        navigation.select(.my)
        navigation.push([.profileEdit], in: .my)

        navigation.select(.my, keepsStack: true)

        #expect(navigation.stack(for: .my) == [.profileEdit])
    }

    @Test("다른 탭을 고르거나 앱이 탭을 바꿔도 떠난 탭과 고른 탭의 스택은 그대로다")
    func switchingKeepsStacks() {
        var navigation = TabNavigation()
        navigation.push([.storyDetail(storyId: "a")], in: .home)
        navigation.push([.chatRoom(chatId: "c")], in: .chat)

        navigation.switchTab(to: .chat)
        #expect(navigation.selectedTab == .chat)
        #expect(navigation.stack(for: .home) == [.storyDetail(storyId: "a")])
        #expect(navigation.stack(for: .chat) == [.chatRoom(chatId: "c")])

        navigation.select(.home)
        #expect(navigation.stack(for: .chat) == [.chatRoom(chatId: "c")])
    }

    @Test("흐름을 마치면 흐름 화면만 걷어내고 목적 탭의 루트를 고른다")
    func returnsToRootAfterFlow() {
        var navigation = TabNavigation()
        navigation.push(
            [.storyDetail(storyId: "a"), .createMethod, .createKeyword(draftId: "d", resume: nil)],
            in: .home
        )
        navigation.push([.legal(.terms)], in: .studio)

        navigation.returnToRoot(of: .studio, removingFrom: .createMethod, in: .home)

        #expect(navigation.selectedTab == .studio)
        #expect(navigation.stack(for: .home) == [.storyDetail(storyId: "a")])
        #expect(navigation.stack(for: .studio).isEmpty)
    }

    @Test("흐름을 마치기 전에 앱이 탭을 바꿨어도 흐름이 놓인 탭에서 걷어낸다")
    func returnsToRootAfterTabSwitch() {
        var navigation = TabNavigation()
        navigation.push([.createMethod, .generalCreate(draftId: "d", resume: false)], in: .home)
        navigation.switchTab(to: .studio)

        navigation.returnToRoot(of: .studio, removingFrom: .createMethod, in: .home)

        #expect(navigation.stack(for: .home).isEmpty)
        #expect(navigation.selectedTab == .studio)
    }

    @Test("외부 진입의 화면 목적지는 지금 탭 스택 위에 쌓고 탭을 바꾸지 않는다")
    func opensScreenDestinationOnCurrentTab() {
        var navigation = TabNavigation()
        navigation.select(.chat)
        navigation.push([.chatRoom(chatId: "c")], in: .chat)

        navigation.open(.stack([.noticeList, .noticeDetail(noticeId: "n")]))

        #expect(navigation.selectedTab == .chat)
        #expect(navigation.stack(for: .chat) == [.chatRoom(chatId: "c"), .noticeList, .noticeDetail(noticeId: "n")])
    }

    @Test("외부 진입의 탭 목적지는 그 탭을 고르고 떠난 탭과 그 탭의 스택을 그대로 둔다")
    func opensTabDestinationKeepingStacks() {
        var navigation = TabNavigation()
        navigation.push([.storyDetail(storyId: "a")], in: .home)
        navigation.push([.createMethod], in: .studio)

        navigation.open(.tab(.studio))

        #expect(navigation.selectedTab == .studio)
        #expect(navigation.stack(for: .home) == [.storyDetail(storyId: "a")])
        #expect(navigation.stack(for: .studio) == [.createMethod])
    }

    @Test("같은 화면 목적지가 이미 맨 위이면 다시 쌓지 않는다")
    func doesNotReopenSameDestination() {
        var navigation = TabNavigation()
        navigation.open(.stack([.storyDetail(storyId: "a")]))
        navigation.open(.stack([.storyDetail(storyId: "a")]))

        #expect(navigation.stack(for: .home) == [.storyDetail(storyId: "a")])
    }

    @Test("다른 탭에서 루트인 탭으로 들어올 때만 진입을 세고 화면이 쌓여 있거나 같은 탭이면 세지 않는다")
    func countsRootEntries() {
        var navigation = TabNavigation()
        #expect(navigation.rootEntryCount(for: .explore) == 0)

        navigation.select(.explore)
        #expect(navigation.rootEntryCount(for: .explore) == 1)
        navigation.select(.explore)
        #expect(navigation.rootEntryCount(for: .explore) == 1)

        navigation.push([.storyDetail(storyId: "s1")], in: .explore)
        navigation.switchTab(to: .studio)
        navigation.switchTab(to: .explore)
        #expect(navigation.rootEntryCount(for: .explore) == 1)

        navigation.pop(in: .explore)
        navigation.select(.home)
        navigation.select(.explore)
        #expect(navigation.rootEntryCount(for: .explore) == 2)
        #expect(navigation.rootEntryCount(for: .home) == 1)
    }

    @Test("흐름 종료와 외부 진입의 탭 목적지는 그 탭의 루트 복귀를 세고 탭 바 선택은 세지 않는다")
    func rootReturns() {
        var navigation = TabNavigation(selectedTab: .home)
        navigation.select(.studio)
        #expect(navigation.rootReturnCount(for: .studio) == 0)
        navigation.push([.createMethod], in: .studio)
        navigation.returnToRoot(of: .studio, removingFrom: .createMethod, in: .studio)
        #expect(navigation.rootReturnCount(for: .studio) == 1)
        navigation.switchTab(to: .home)
        navigation.open(.tab(.studio))
        #expect(navigation.rootReturnCount(for: .studio) == 2)
        #expect(navigation.rootReturnCount(for: .home) == 0)
    }

    @Test("간편 제작에서 충전으로 떠나면 퍼널을 걷고 제작 탭 루트 위에 충전 하나만 쌓아 뒤로 가면 다시 읽은 루트다")
    func chargeFromSimpleCreation() {
        var navigation = TabNavigation(selectedTab: .studio)
        navigation.push(
            [
                .createMethod, .createStoryline(draftId: "d", resume: nil),
                .createAdditionalInfo(draftId: "d", storylineIndex: 0),
            ],
            in: .studio
        )

        navigation.returnToRoot(of: .studio, removingFrom: .createMethod, in: .studio)
        navigation.push([.creditCharge(initialTab: .freeCharge)], in: .studio)

        #expect(navigation.stack(for: .studio) == [.creditCharge(initialTab: .freeCharge)])
        #expect(navigation.rootReturnCount(for: .studio) == 1)
        navigation.pop(in: .studio)
        #expect(navigation.stack(for: .studio).isEmpty)
    }

    @Test("맨 위 화면을 바꾸면 아래 화면은 그대로다")
    func replaceTop() {
        var navigation = TabNavigation(selectedTab: .studio)
        navigation.push([.createMethod, .createKeyword(draftId: "d", resume: nil)], in: .studio)
        navigation.replaceTop(with: .createStoryline(draftId: "d", resume: nil), in: .studio)
        #expect(navigation.stack(for: .studio) == [.createMethod, .createStoryline(draftId: "d", resume: nil)])
    }

    @Test("채팅방을 바꾸면 같은 자리에서 바뀌고 위아래 화면은 그대로다")
    func replaceChatRoom() {
        var navigation = TabNavigation(selectedTab: .chat)
        navigation.push([.storyDetail(storyId: "s"), .chatRoom(chatId: "a")], in: .chat)
        navigation.replace(.chatRoom(chatId: "a"), with: .chatRoom(chatId: "b"), in: .chat)
        #expect(navigation.stack(for: .chat) == [.storyDetail(storyId: "s"), .chatRoom(chatId: "b")])

        navigation.push([.creditCharge(initialTab: .purchase)], in: .chat)
        navigation.replace(.chatRoom(chatId: "b"), with: .chatRoom(chatId: "c"), in: .chat)
        #expect(
            navigation.stack(for: .chat) == [
                .storyDetail(storyId: "s"), .chatRoom(chatId: "c"), .creditCharge(initialTab: .purchase),
            ]
        )
    }

    @Test("바꿀 채팅방을 이미 떠났으면 보고 있는 화면을 바꾸지 않는다")
    func replaceLeftChatRoom() {
        var navigation = TabNavigation(selectedTab: .chat)
        navigation.push([.storyDetail(storyId: "s"), .chatRoom(chatId: "a")], in: .chat)
        navigation.pop(in: .chat)
        navigation.replace(.chatRoom(chatId: "a"), with: .chatRoom(chatId: "b"), in: .chat)
        #expect(navigation.stack(for: .chat) == [.storyDetail(storyId: "s")])
    }
}
