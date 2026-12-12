import ManyakChat
import ManyakDesignSystem
import ManyakNavigation
import ManyakOnboarding
import SwiftUI

/// 동의를 마친 회원의 루트입니다. 가입 온보딩이 대기 중이면 메인 셸 대신 온보딩을 보입니다.
///
/// 대기 표시를 읽기 전에는 메인 셸을 그리지 않아 홈이 스쳤다가 온보딩으로 바뀌지 않습니다. 온보딩을 마치면 완료 계기가
/// 정한 탭과 스택으로 메인 셸을 처음 그리고 이 실행에서 복원 탭을 쓰지 않습니다. 보류한 외부 진입은 셸이 나타난 뒤 소비합니다.
struct MemberRoot: View {
    @Environment(\.manyakTheme) private var theme

    let services: AppServices
    /// 온보딩 없이 셸을 그릴 때의 첫 탭입니다.
    let initialTab: MainTab
    @Binding var lastSelectedTab: String?
    let onShellAppear: () -> Void
    /// Debug에서 기기의 대기 표시를 건드리지 않고 온보딩을 보입니다. 마쳐도 표시를 지우지 않습니다.
    var forcesOnboarding = false

    @State private var completion: StoryOnboardingCompletion?
    @State private var debugFinished = false

    private var isPending: Bool? {
        forcesOnboarding ? !debugFinished : services.storyOnboarding.isPending
    }

    var body: some View {
        switch isPending {
        case nil:
            theme.colors.surface
                .ignoresSafeArea()
                .task { services.storyOnboarding.reload() }
        case true?:
            StoryOnboardingRoot(services: services, onComplete: complete)
        case false?:
            let start = completion.map(Self.shellStart) ?? (tab: initialTab, stack: [])
            MainShell(
                services: services,
                selectedTab: start.tab,
                initialStack: start.stack,
                lastSelectedTab: $lastSelectedTab
            )
            .onAppear(perform: onShellAppear)
        }
    }

    /// 완료 계기를 먼저 남겨 대기 표시가 꺼지며 그려지는 셸이 그 탭과 스택으로 시작하게 합니다.
    private func complete(_ completion: StoryOnboardingCompletion) {
        guard isPending == true else { return }
        self.completion = completion
        if forcesOnboarding {
            debugFinished = true
        } else {
            services.storyOnboarding.complete()
        }
        services.analytics.track(completion.analyticsEvent)
    }

    /// 채팅은 홈 탭에 채팅방(상세에서 시작했으면 상세와 채팅방), 직접 만들기는 제작 탭에 새 간편 제작입니다.
    static func shellStart(_ completion: StoryOnboardingCompletion) -> (tab: MainTab, stack: [Route]) {
        switch completion {
        case .chat(let storyId, let chatId, let fromDetail):
            let chat = Route.chatRoom(chatId: chatId)
            return (.home, fromDetail ? [.storyDetail(storyId: storyId), chat] : [chat])
        case .create:
            return (.studio, [.createKeyword(draftId: UUID().uuidString.lowercased(), resume: nil)])
        }
    }
}

/// 가입 온보딩과 그 위에 쌓는 상세의 자체 스택입니다. 탭 바와 뒤로 조작이 없어 완료 전에 건너뛸 수 없습니다.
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
                clock: services.clock
            )
        )
    }

    var body: some View {
        let navigator = TabNavigator(
            push: { stack.append($0) },
            pushRoutes: { stack.append(contentsOf: $0) },
            replaceTop: {
                if !stack.isEmpty { stack.removeLast() }
                if stack.last != $0 { stack.append($0) }
            },
            replace: { if let index = stack.lastIndex(of: $0) { stack[index] = $1 } },
            pop: { if !stack.isEmpty { stack.removeLast() } },
            switchTab: { _ in },
            returnToRoot: { _, _ in stack.removeAll() }
        )
        NavigationStack(path: $stack) {
            StoryOnboardingScreen(
                store: store,
                onOpenStory: { navigator.push(.storyDetail(storyId: $0)) },
                onChatStarted: { onComplete(.chat(storyId: $0, chatId: $1, fromDetail: false)) },
                onCreate: { onComplete(.create) }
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
