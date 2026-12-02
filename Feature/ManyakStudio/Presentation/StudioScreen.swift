import ManyakCommon
import ManyakDesignSystem
import Observation
import SwiftUI

/// 제작 탭 루트입니다. "진행 중"(만들던 스토리와 검수 제출본)과 "내 스토리"(완성 요청과 완성된 스토리) 두 구역을 둡니다.
///
/// 탭 루트 헤더와 종 버튼은 앱이 붙이고, 이 화면은 그 오른쪽에 막대 글자 버튼 만들기를 둡니다. `refreshToken`이 바뀌면 보이는지와 관계없이 목록을 바로 다시 읽습니다.
public struct StudioScreen: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakToast) private var toast
    @Environment(\.scenePhase) private var scenePhase
    @State private var store: StudioStore
    private let refreshToken: Int
    private let onCreate: () -> Void
    private let onResume: (CreationDraftSummary) -> Void
    private let onOpenStory: (String) -> Void
    private let onOpenSubmission: (String) -> Void
    private let onOpenHome: () -> Void

    /// - Parameter onOpenHome: 첫 진입 안내의 "오리지널 스토리 보기"입니다. 탭 바에서 홈을 고른 것처럼 홈 탭으로 갑니다.
    public init(
        store: StudioStore,
        refreshToken: Int,
        onCreate: @escaping () -> Void,
        onResume: @escaping (CreationDraftSummary) -> Void,
        onOpenStory: @escaping (String) -> Void,
        onOpenSubmission: @escaping (String) -> Void,
        onOpenHome: @escaping () -> Void
    ) {
        _store = State(wrappedValue: store)
        self.refreshToken = refreshToken
        self.onCreate = onCreate
        self.onResume = onResume
        self.onOpenStory = onOpenStory
        self.onOpenSubmission = onOpenSubmission
        self.onOpenHome = onOpenHome
    }

    public var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.colors.surface)
            .toolbar {
                if store.state.showsCreateButton {
                    // 앱이 먼저 붙인 종 버튼 뒤, 막대 오른쪽 끝에 둡니다. 성격이 다른 동작이라 바탕을 나눕니다.
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                    ToolbarItem(placement: .topBarTrailing) {
                        ManyakToolbarTextButton(StudioText.createStoryShort) { store.send(.createTapped) }
                            .accessibilityLabel(StudioText.createStory)
                    }
                }
            }
            // 조건이 바뀌면 작업이 취소되어 기다리던 단계를 열지 않습니다.
            .task(id: store.state.tutorialScreen) { await store.tutorial.drive(screen: store.state.tutorialScreen) }
            .manyakTutorialDialog(
                store.tutorial.stage == .completing ? tutorialContent : nil,
                onPrimary: {
                    store.tutorial.primary()
                    onOpenHome()
                },
                onSecondary: { store.tutorial.secondary() }
            )
            .onAppear { store.send(.appeared) }
            .onDisappear { store.send(.disappeared) }
            .onChange(of: scenePhase) { _, phase in store.send(.foregroundChanged(isActive: phase == .active)) }
            .onChange(of: refreshToken) { store.send(.refreshRequested) }
            .task {
                for await effect in store.effects() {
                    switch effect {
                    case .openCreate: onCreate()
                    case .resume(let draft): onResume(draft)
                    case .openStory(let storyId): onOpenStory(storyId)
                    case .openSubmission(let submissionId): onOpenSubmission(submissionId)
                    case .showMessage(let message): toast?.show(StudioText.message(message), length: .short)
                    }
                }
            }
    }

    private var tutorialContent: ManyakTutorialDialogContent {
        ManyakTutorialDialogContent(
            message: StudioText.tutorialCompleting,
            primary: StudioText.tutorialOriginals,
            secondary: StudioText.tutorialClose
        )
    }

    @ViewBuilder
    private var content: some View {
        switch store.state.content {
        case .loading:
            // 골격 카드가 화면보다 길어도 헤더 아래에서 시작하도록 스크롤 안에 둡니다. 밖에 두면 넘친 높이만큼
            // 위아래로 밀려 상태 막대 밑까지 올라갑니다.
            ScrollView {
                ManyakSkeleton {
                    VStack(spacing: 0) {
                        ForEach(0..<5, id: \.self) { _ in StudioSkeletonCard() }
                    }
                }
            }
            .scrollDisabled(true)
            .accessibilityElement()
            .accessibilityLabel(StudioText.loading)
        case .failed:
            ManyakLoadFailedView(message: StoryText.loadFailed) { store.send(.retry) }
        case .empty:
            ManyakContentUnavailableView(StudioText.empty)
        case .list:
            list
        }
    }

    private var list: some View {
        let state = store.state
        return ScrollView {
            LazyVStack(spacing: 0) {
                if state.progressCount > 0 {
                    StudioSectionHeader(
                        title: StudioText.sectionProgress,
                        count: state.progressCount,
                        topSpacing: theme.spacing.compact
                    )
                    ForEach(state.drafts) { draft in
                        StudioDraftCard(draft: draft) { store.send(.resumeTapped(draft)) }
                    }
                    ForEach(state.submissions) { submission in
                        StudioSubmissionCard(submission: submission) {
                            store.send(.submissionEditTapped(submission))
                        }
                    }
                }
                if state.storyCount > 0 {
                    StudioSectionHeader(
                        title: StudioText.sectionStories,
                        count: state.storyCount,
                        topSpacing: state.progressCount > 0 ? theme.spacing.section : theme.spacing.compact
                    )
                }
                ForEach(state.completions) { request in
                    StudioCompletionCard(
                        request: request,
                        onOpenStory: { store.send(.completedStoryTapped(storyId: $0)) }
                    )
                }
                if state.isListLoading {
                    ManyakSkeleton {
                        VStack(spacing: 0) { ForEach(0..<5, id: \.self) { _ in StudioSkeletonCard() } }
                    }
                } else {
                    TimelineView(.periodic(from: .now, by: 60)) { timeline in
                        LazyVStack(spacing: 0) {
                            ForEach(Array(state.stories.enumerated()), id: \.element.id) { position, story in
                                StudioStoryCard(story: story, now: timeline.date) {
                                    store.send(.storyTapped(storyId: story.id, position: position))
                                }
                            }
                        }
                    }
                }
                if state.loadFailed && !state.isListLoading {
                    ManyakLoadFailedView(message: StoryText.loadFailed) { store.send(.retry) }
                        .padding(.vertical, theme.spacing.block)
                }
            }
        }
        .manyakRefreshable { [store] in await pullToRefresh(store) }
    }
}

/// 새로고침 표시자는 이번 새로고침이 끝날 때까지 둡니다.
@MainActor
private func pullToRefresh(_ store: StudioStore) async {
    let completions = store.state.refreshCompletions
    store.send(.pullToRefresh)
    for await done in Observations({ store.state.refreshCompletions > completions }) where done {
        return
    }
}
