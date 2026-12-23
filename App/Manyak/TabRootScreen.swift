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
    /// 이 탭으로 들어올 때 떠난 탭의 막대에 보이던 탭 전용 버튼입니다.
    let carried: TabAccessory?
    /// 고른 동안 막대에 보이는 탭 전용 버튼을 라우터에 알립니다.
    let reportAccessory: (TabAccessory?) -> Void

    var body: some View {
        switch tab {
        case .home:
            HomeScreen(
                store: HomeStore(
                    sections: services.storyLists,
                    authorBlocks: services.authorBlockRequests.changes,
                    analytics: services.analytics,
                    clock: services.clock
                ),
                onOpenStory: { navigator.push(.storyDetail(storyId: $0)) },
                footer: {
                    ManyakBusinessInfoFooter(
                        onOpenTerms: { navigator.push(.legal(.terms)) },
                        onOpenPrivacy: { navigator.push(.legal(.privacy)) }
                    )
                }
            )
            .tabRootHeader(.home)
            .tabRootTrailingBar(bar)
        case .chat:
            Group {
                if services.access.isMember {
                    chatList
                } else {
                    GuestTabPrompt(message: "guest_chat_login_prompt") { services.access.requestLogin() }
                }
            }
            .tabRootHeader(.chat)
            .tabRootTrailingBar(bar)
        case .studio:
            if services.access.isMember {
                // 만들기 버튼은 제작 목록 상태로 들고 나므로 Store를 쥔 경로가 다른 탭과 같은 오른쪽 버튼 줄을 붙입니다.
                StudioRoute(store: studioStore, navigator: navigator, refreshToken: rootReturn, bar: bar)
            } else {
                GuestTabPrompt(message: "guest_studio_login_prompt") { services.access.requestLogin() }
                    .tabRootHeader(.studio)
                    .tabRootTrailingBar(bar)
            }
        case .explore:
            ExploreScreen(
                store: ExploreStore(
                    pages: services.storyLists,
                    authorBlocks: services.authorBlockRequests.changes,
                    analytics: services.analytics,
                    clock: services.clock
                ),
                entry: rootEntry,
                onOpenStory: { navigator.push(.storyDetail(storyId: $0)) }
            )
            .tabRootHeader(.explore)
            .tabRootTrailingBar(bar, accessory: .search) { navigator.push(.storySearch) }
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
                    isMember: { services.access.isMember },
                    signOut: { [termination = services.termination] in await termination.signOut() }
                ),
                hasNewNotice: services.noticeUnread.hasUnread,
                onLogin: { services.access.requestLogin() },
                onNavigate: { navigator.push($0) }
            )
            .tabRootHeader(.my)
        }
    }

    private var chatList: some View {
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
    }
}

/// 회원만 쓰는 탭에서 게스트가 보는 로그인 안내입니다.
private struct GuestTabPrompt: View {
    @Environment(\.manyakTheme) private var theme

    let message: LocalizedStringResource
    let onLogin: () -> Void

    var body: some View {
        ManyakContentUnavailableView(String(localized: message)) {
            ManyakButton(String(localized: "guest_login"), action: onLogin)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.surface)
    }
}

/// 탭 루트 막대 오른쪽의 탭 전용 버튼입니다.
enum TabAccessory: Hashable {
    /// 탐색의 검색
    case search
    /// 제작의 만들기
    case create
}

/// 탭 루트 오른쪽 버튼 줄에 필요한 앱 값입니다.
struct TabRootBar {
    let services: AppServices
    let navigator: TabNavigator
    let isSelected: Bool
    let carried: TabAccessory?
    let report: (TabAccessory?) -> Void
}

extension TabRootScreen {
    fileprivate var bar: TabRootBar {
        TabRootBar(
            services: services,
            navigator: navigator,
            isSelected: isSelected,
            carried: carried,
            report: reportAccessory
        )
    }
}

extension View {
    /// 탭 루트 헤더의 오른쪽 버튼 줄입니다. 맨 오른쪽은 종 버튼이고, 탭 전용 버튼(탐색의 검색, 제작의 만들기)은 모두
    /// 이 한 경로로 그 왼쪽에 붙습니다. 탭을 오가면 떠난 탭의 버튼에서 이 탭의 버튼으로 변형됩니다.
    ///
    /// - Parameter action: 이 탭의 탭 전용 버튼 동작입니다. 떠난 탭에서 이어받은 버튼은 바뀌기 직전 한순간만 보이므로
    ///   같은 동작을 줍니다.
    fileprivate func tabRootTrailingBar(
        _ bar: TabRootBar,
        accessory: TabAccessory? = nil,
        action: @escaping () -> Void = {}
    ) -> some View {
        manyakTabRootTrailingBar(
            isSelected: bar.isSelected,
            accessory: accessory,
            carried: bar.carried,
            onDisplay: bar.report
        ) { kind in
            switch kind {
            case .search: ExploreSearchButton(action: action)
            case .create: StudioCreateButton(action: action)
            }
        } trailing: {
            NotificationBellButton(hasUnread: bar.services.notificationUnread.hasUnread) {
                bar.navigator.push(.notificationInbox)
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
            options: StudioOptionServices(deletion: StoryDeletionAPI(client: services.authorizedClient)),
            analytics: services.analytics,
            clock: services.clock,
            tutorial: services.createTutorial
        )
    }
}

/// 제작 탭 루트입니다. 헤더의 만들기 버튼이 목록 상태를 따르므로 Store를 여기서 쥐고 화면과 헤더가 함께 씁니다.
private struct StudioRoute: View {
    @State private var store: StudioStore
    let navigator: TabNavigator
    let refreshToken: Int
    let bar: TabRootBar

    init(store: StudioStore, navigator: TabNavigator, refreshToken: Int, bar: TabRootBar) {
        _store = State(wrappedValue: store)
        self.navigator = navigator
        self.refreshToken = refreshToken
        self.bar = bar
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
        .tabRootTrailingBar(bar, accessory: store.showsCreateButton ? .create : nil) { store.send(.createTapped) }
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
