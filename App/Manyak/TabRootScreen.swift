import ManyakChat
import ManyakCommon
import ManyakDesignSystem
import ManyakHome
import ManyakMy
import ManyakNavigation
import ManyakNotification
import ManyakStudio
import SwiftUI

/// 다섯 탭의 루트 화면을 고르는 조립 지점입니다.
///
/// 기능 작업은 자기 탭의 자리 표시를 기능 화면으로 바꾸고 화면이 받는 이동 콜백을 `navigator`에서 꺼내 넘깁니다.
/// 기능 화면은 스택을 직접 바꾸지 않습니다.
struct TabRootScreen: View {
    let tab: MainTab
    let services: AppServices
    let navigator: TabNavigator
    /// 다른 탭에서 루트인 이 탭으로 들어온 횟수입니다.
    let rootEntry: Int
    /// 흐름 종료나 외부 진입이 이 탭의 루트를 연 횟수입니다.
    let rootReturn: Int
    /// 탭 바에서 지금 고른 탭인지입니다. 헤더의 탭 전용 버튼이 탭에 들어올 때 나타나게 합니다.
    let isSelected: Bool

    var body: some View {
        switch tab {
        case .home:
            HomeScreen(
                store: HomeStore(sections: services.storyLists, analytics: services.analytics, clock: services.clock),
                onOpenStory: { navigator.push(.storyDetail(storyId: $0)) },
                footer: {
                    ManyakBusinessInfoFooter(
                        onOpenTerms: { navigator.push(.legal(.terms)) },
                        onOpenPrivacy: { navigator.push(.legal(.privacy)) }
                    )
                }
            )
            .tabRootHeader(.home)
            .tabRootTrailingBar(services: services, navigator: navigator, isSelected: isSelected)
        case .chat:
            ChatListRoute(
                store: ChatListStore(
                    source: ChatListAPI(client: services.authorizedClient),
                    changes: services.chatListChanges,
                    options: ChatListOptionServices(
                        actions: ChatRoomAPI(client: services.authorizedClient, listChanges: services.chatListChanges),
                        reports: services.reportSubmitter,
                        webURL: services.webURL
                    ),
                    analytics: services.analytics,
                    clock: services.clock
                ),
                onOpenChat: { navigator.push(.chatRoom(chatId: $0)) }
            )
            .tabRootHeader(.chat)
            .tabRootTrailingBar(services: services, navigator: navigator, isSelected: isSelected)
        case .studio:
            StudioScreen(
                store: StudioStore(
                    lists: services.studioLists,
                    progress: services.creationProgress,
                    options: StudioOptionServices(
                        deletion: StoryDeletionAPI(client: services.authorizedClient),
                        reports: services.reportSubmitter
                    ),
                    analytics: services.analytics,
                    clock: services.clock,
                    tutorial: services.createTutorial
                ),
                refreshToken: rootReturn,
                onCreate: { navigator.push(.createMethod) },
                onResume: { navigator.pushRoutes($0.resumeRoutes) },
                onOpenStory: { navigator.push(.storyDetail(storyId: $0)) },
                onOpenSubmission: { navigator.push(.generalResubmission(submissionId: $0)) },
                onEditStory: { navigator.push(.storyEdit(storyId: $0)) },
                onOpenHome: { navigator.switchTab(.home) },
                // 만들기 버튼이 종 왼쪽에 오도록 제작 화면이 종을 자기 툴바 끝에 둡니다.
                notificationButton: {
                    NotificationBellButton(hasUnread: services.notificationUnread.hasUnread) {
                        navigator.push(.notificationInbox)
                    }
                }
            )
            .tabRootHeader(.studio)
        case .explore:
            ExploreScreen(
                store: ExploreStore(pages: services.storyLists, analytics: services.analytics, clock: services.clock),
                entry: rootEntry,
                onOpenStory: { navigator.push(.storyDetail(storyId: $0)) }
            )
            .tabRootHeader(.explore)
            .tabRootTrailingBar(services: services, navigator: navigator, isSelected: isSelected) {
                ExploreSearchButton { navigator.push(.storySearch) }
            }
        case .my:
            MyScreen(
                store: MyStore(
                    profiles: services.memberProfiles,
                    linker: AccountLinker(
                        api: AccountLinkAPI(client: services.authorizedClient),
                        identity: services.providers
                    ),
                    themes: services.themeModes,
                    policy: services.creditPolicy,
                    analytics: services.analytics,
                    appVersion: services.appVersion,
                    signOut: { [termination = services.termination] in await termination.signOut() }
                ),
                hasNewNotice: services.noticeUnread.hasUnread,
                onNavigate: { navigator.push($0) }
            )
            .tabRootHeader(.my)
        }
    }
}

extension View {
    /// 홈과 채팅 탭 루트 헤더의 오른쪽 끝 종 버튼입니다. 제작은 만들기 버튼 때문에 화면이 종을 직접 둡니다.
    /// 누르면 이 탭 스택에 알림함을 쌓습니다.
    fileprivate func tabRootTrailingBar(services: AppServices, navigator: TabNavigator, isSelected: Bool) -> some View {
        tabRootTrailingBar(services: services, navigator: navigator, isSelected: isSelected) { EmptyView() }
    }

    /// 종 버튼 왼쪽에 탭 전용 버튼(탐색의 검색)을 더한 헤더입니다.
    ///
    /// 종은 모든 탭에서 같은 자리에 있고, 탭 전용 버튼은 그 탭에 들어올 때마다 종 왼쪽에 따로 떠오릅니다. 하위 화면에서
    /// 루트로 돌아올 때는 이미 떠 있어 다시 나타나지 않습니다.
    fileprivate func tabRootTrailingBar<Accessory: View>(
        services: AppServices,
        navigator: TabNavigator,
        isSelected: Bool,
        @ViewBuilder accessory: () -> Accessory
    ) -> some View {
        modifier(
            TabRootTrailingBar(
                hasUnread: services.notificationUnread.hasUnread,
                isSelected: isSelected,
                onOpenInbox: { navigator.push(.notificationInbox) },
                accessory: accessory()
            )
        )
    }
}

private struct TabRootTrailingBar<Accessory: View>: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    /// 탭을 떠날 때 숨겼다가 들어올 때 애니메이션으로 보입니다. 시스템 막대가 유리 바탕을 늘이며 버튼을 들입니다.
    @State private var showsAccessory = false

    let hasUnread: Bool
    let isSelected: Bool
    let onOpenInbox: () -> Void
    let accessory: Accessory

    func body(content: Content) -> some View {
        content
            .toolbar {
                if Accessory.self != EmptyView.self, showsAccessory {
                    ToolbarItem(placement: .topBarTrailing) {
                        accessory
                    }
                    // 다른 화면으로 가는 두 아이콘이지만 종이 탭마다 같은 바탕으로 남도록 바탕을 나눕니다.
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NotificationBellButton(hasUnread: hasUnread, action: onOpenInbox)
                }
            }
            .onChange(of: isSelected, initial: true) { _, selected in
                guard selected else {
                    showsAccessory = false
                    return
                }
                withAnimation(theme.motion.expand) { showsAccessory = true }
            }
    }
}

/// 채팅 목록에 장면 단계를 전달합니다. 알림 센터나 앱 전환기처럼 `inactive`에만 머무는 전환은 복귀로 세지 않습니다.
private struct ChatListRoute: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var store: ChatListStore
    let onOpenChat: (String) -> Void

    init(store: ChatListStore, onOpenChat: @escaping (String) -> Void) {
        _store = State(wrappedValue: store)
        self.onOpenChat = onOpenChat
    }

    var body: some View {
        ChatListScreen(store: store, onOpenChat: onOpenChat)
            .onChange(of: scenePhase) { old, _ in
                if old == .background { store.send(.leftBackground) }
            }
    }
}

extension CreationDraftSummary {
    /// 이어서 만들 화면입니다. 기기 추가 정보 초안은 스토리라인 위에 추가 정보를 쌓아 엽니다. 서버 초안 카드는
    /// 단계를 읽은 스토리라인 단계가 추가 정보로 넘어갑니다.
    fileprivate var resumeRoutes: [Route] {
        let source: DraftResume = onServer ? .server : .device
        return switch resumePoint {
        case .keyword:
            [.createKeyword(draftId: draftId, resume: source)]
        case .storyline:
            [.createStoryline(draftId: draftId, resume: source)]
        case .additionalInfo(let index):
            [
                .createStoryline(draftId: draftId, resume: source),
                .createAdditionalInfo(draftId: draftId, storylineIndex: index),
            ]
        case .general:
            [.generalCreate(draftId: draftId, resume: true)]
        }
    }
}
