import ManyakChat
import ManyakDesignSystem
import ManyakNavigation
import ManyakOnboarding
import SwiftUI

/// 메인 화면의 루트입니다. 온보딩을 아직 보지 않은 기기의 게스트에게는 메인 셸 대신 온보딩을 먼저 보입니다.
///
/// 온보딩을 보일지는 만들어질 때 한 번 정합니다. 온보딩에서 로그인해도 온보딩에 남아 채팅 생성이나 직접 만들기를 이어 가고,
/// 마치면 완료 계기가 정한 탭과 스택으로 메인 셸을 처음 그립니다. 보류한 외부 진입은 셸이 나타난 뒤 소비합니다.
/// 온보딩을 다시 보려면 실행 인자 `-story_onboarding_seen NO`를 줍니다.
struct MainRoot: View {
    let services: AppServices
    /// 온보딩 없이 셸을 그릴 때의 첫 탭입니다.
    let initialTab: MainTab
    @Binding var lastSelectedTab: String?
    let onShellAppear: () -> Void

    @State private var showsOnboarding: Bool
    @State private var completion: StoryOnboardingCompletion?

    init(
        services: AppServices,
        initialTab: MainTab,
        lastSelectedTab: Binding<String?>,
        onShellAppear: @escaping () -> Void
    ) {
        self.services = services
        self.initialTab = initialTab
        _lastSelectedTab = lastSelectedTab
        self.onShellAppear = onShellAppear
        _showsOnboarding = State(initialValue: services.storyOnboarding.isPending && !services.access.isMember)
    }

    var body: some View {
        if showsOnboarding {
            StoryOnboardingRoot(services: services, onComplete: complete)
        } else {
            let start = completion.map(Self.shellStart) ?? (tab: initialTab, stack: [])
            MainShell(
                services: services,
                selectedTab: start.tab,
                initialStack: start.stack,
                lastSelectedTab: $lastSelectedTab
            )
            .onAppear {
                // 회원으로 시작한 기기도 로그아웃 뒤 온보딩을 보지 않도록 셸을 본 것으로 적습니다. 적는 곳은 여기뿐입니다.
                services.storyOnboarding.complete()
                onShellAppear()
            }
        }
    }

    private func complete(_ completion: StoryOnboardingCompletion) {
        guard showsOnboarding else { return }
        self.completion = completion
        showsOnboarding = false
        services.analytics.track(completion.analyticsEvent)
    }

    /// 채팅은 홈 탭에 채팅방(상세에서 시작했으면 상세와 채팅방), 직접 만들기는 제작 탭에 새 간편 제작, 둘러보기는 홈입니다.
    static func shellStart(_ completion: StoryOnboardingCompletion) -> (tab: MainTab, stack: [Route]) {
        switch completion {
        case .chat(let storyId, let chatId, let fromDetail):
            let chat = Route.chatRoom(chatId: chatId)
            return (.home, fromDetail ? [.storyDetail(storyId: storyId), chat] : [chat])
        case .create:
            return (.studio, [.createKeyword(draftId: UUID().uuidString.lowercased(), resume: nil)])
        case .browse:
            return (.home, [])
        }
    }
}

/// 온보딩과 그 위에 쌓는 상세의 자체 스택입니다. 탭 바가 없습니다.
private struct StoryOnboardingRoot: View {
    let services: AppServices
    let onComplete: (StoryOnboardingCompletion) -> Void

    @State private var stack: [Route] = []
    @State private var store: StoryOnboardingStore

    init(services: AppServices, onComplete: @escaping (StoryOnboardingCompletion) -> Void) {
        self.services = services
        self.onComplete = onComplete
        _store = State(
            initialValue: StoryOnboardingStore(
                stories: services.storyLists,
                chats: ChatStartAPI(client: services.authorizedClient, listChanges: services.chatListChanges),
                analytics: services.analytics,
                clock: services.clock,
                isMember: { services.access.isMember }
            )
        )
    }

    var body: some View {
        let navigator = TabNavigator(
            push: { if services.access.allows([$0]) { stack.append($0) } },
            pushRoutes: { if services.access.allows($0) { stack.append(contentsOf: $0) } },
            replaceTop: {
                if !stack.isEmpty { stack.removeLast() }
                if stack.last != $0 { stack.append($0) }
            },
            replace: { if let index = stack.lastIndex(of: $0) { stack[index] = $1 } },
            pop: { if !stack.isEmpty { stack.removeLast() } },
            remove: { if let index = stack.lastIndex(of: $0) { stack.remove(at: index) } },
            switchTab: { _ in },
            returnToRoot: { _, _ in stack.removeAll() }
        )
        NavigationStack(path: $stack) {
            StoryOnboardingScreen(
                store: store,
                onOpenStory: { navigator.push(.storyDetail(storyId: $0)) },
                onChatStarted: { onComplete(.chat(storyId: $0, chatId: $1, fromDetail: false)) },
                onCreate: { onComplete(.create) },
                onBrowse: { onComplete(.browse) },
                onLoginRequired: { services.access.requestLogin(then: $0) }
            )
            .navigationDestination(for: Route.self) { route in
                RouteScreen(
                    route: route,
                    services: services,
                    navigator: navigator,
                    onStoryChatStarted: { onComplete(.chat(storyId: $0, chatId: $1, fromDetail: true)) }
                )
            }
        }
    }
}
