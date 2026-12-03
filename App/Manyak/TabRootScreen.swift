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
            .notificationBell(services: services, navigator: navigator)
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
            .notificationBell(services: services, navigator: navigator)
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
            // 탐색은 종 버튼 바로 왼쪽에 검색 버튼을 둡니다. 둘 다 다른 화면으로 가는 아이콘이라 시스템이 한 바탕에 묶습니다.
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    ExploreSearchButton { navigator.push(.storySearch) }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NotificationBellButton(hasUnread: services.notificationUnread.hasUnread) {
                        navigator.push(.notificationInbox)
                    }
                }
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
    /// 홈과 채팅 탭 루트 헤더 오른쪽의 종 버튼입니다. 탐색은 검색 버튼과 함께, 제작은 만들기 버튼과 함께 따로 둡니다.
    /// 누르면 이 탭 스택에 알림함을 쌓습니다.
    fileprivate func notificationBell(services: AppServices, navigator: TabNavigator) -> some View {
        toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NotificationBellButton(hasUnread: services.notificationUnread.hasUnread) {
                    navigator.push(.notificationInbox)
                }
            }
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
