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
            // 만들기 버튼은 제작 목록 상태로 들고 나므로 Store를 쥔 경로가 다른 탭과 같은 오른쪽 버튼 줄을 붙입니다.
            StudioRoute(
                store: studioStore,
                services: services,
                navigator: navigator,
                refreshToken: rootReturn,
                isSelected: isSelected
            )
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
    /// 홈과 채팅 탭 루트 헤더의 오른쪽 끝 종 버튼입니다. 누르면 이 탭 스택에 알림함을 쌓습니다.
    fileprivate func tabRootTrailingBar(services: AppServices, navigator: TabNavigator, isSelected: Bool) -> some View {
        tabRootTrailingBar(services: services, navigator: navigator, isSelected: isSelected, showsAccessory: false) {
            EmptyView()
        }
    }

    /// 종 버튼 왼쪽에 탭 전용 버튼(탐색의 검색, 제작의 만들기)을 더한 헤더입니다. 탭 전용 버튼은 모두 이 한 경로로 붙고
    /// 탭에 들어올 때 종에서 갈라져 나옵니다.
    fileprivate func tabRootTrailingBar<Accessory: View>(
        services: AppServices,
        navigator: TabNavigator,
        isSelected: Bool,
        showsAccessory: Bool = true,
        @ViewBuilder accessory: () -> Accessory
    ) -> some View {
        manyakTabRootTrailingBar(isSelected: isSelected, showsAccessory: showsAccessory, accessory: accessory) {
            NotificationBellButton(hasUnread: services.notificationUnread.hasUnread) {
                navigator.push(.notificationInbox)
            }
        }
    }
}

extension TabRootScreen {
    private var studioStore: StudioStore {
        #if DEBUG
            // `-debugShell YES -studioScenario list`처럼 주면 서버 대신 확인용 목록으로 탭 전환을 녹화합니다.
            let defaults = UserDefaults.standard
            if defaults.bool(forKey: "debugShell"), defaults.string(forKey: "studioScenario") != nil {
                return StudioPreview.makeStore()
            }
        #endif
        return StudioStore(
            lists: services.studioLists,
            progress: services.creationProgress,
            options: StudioOptionServices(
                deletion: StoryDeletionAPI(client: services.authorizedClient),
                reports: services.reportSubmitter
            ),
            analytics: services.analytics,
            clock: services.clock,
            tutorial: services.createTutorial
        )
    }
}

/// 제작 탭 루트입니다. 헤더의 만들기 버튼이 목록 상태를 따르므로 Store를 여기서 쥐고 화면과 헤더가 함께 씁니다.
private struct StudioRoute: View {
    @State private var store: StudioStore
    let services: AppServices
    let navigator: TabNavigator
    let refreshToken: Int
    let isSelected: Bool

    init(store: StudioStore, services: AppServices, navigator: TabNavigator, refreshToken: Int, isSelected: Bool) {
        _store = State(wrappedValue: store)
        self.services = services
        self.navigator = navigator
        self.refreshToken = refreshToken
        self.isSelected = isSelected
    }

    var body: some View {
        StudioScreen(
            store: store,
            refreshToken: refreshToken,
            onCreate: { navigator.push(.createMethod) },
            onResume: { navigator.pushRoutes($0.resumeRoutes) },
            onOpenStory: { navigator.push(.storyDetail(storyId: $0)) },
            onOpenSubmission: { navigator.push(.generalResubmission(submissionId: $0)) },
            onEditStory: { navigator.push(.storyEdit(storyId: $0)) },
            onOpenHome: { navigator.switchTab(.home) }
        )
        .tabRootHeader(.studio)
        .tabRootTrailingBar(
            services: services,
            navigator: navigator,
            isSelected: isSelected,
            showsAccessory: store.showsCreateButton
        ) {
            StudioCreateButton(store: store)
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
