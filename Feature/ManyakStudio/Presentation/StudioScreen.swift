import ManyakCommon
import ManyakDesignSystem
import Observation
import SwiftUI

/// 제작 탭 루트입니다. "진행 중"(만들던 스토리와 검수 제출본)과 "내 스토리"(완성 요청과 완성된 스토리) 두 구역을 둡니다.
///
/// 탭 루트 헤더와 종 버튼은 앱이 붙입니다. `refreshToken`이 바뀌면 보이는지와 관계없이 목록을 바로 다시 읽습니다.
public struct StudioScreen: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakToast) private var toast
    @Environment(\.scenePhase) private var scenePhase
    @State private var store: StudioStore
    @State private var isAtTop = true
    private let refreshToken: Int
    private let onCreate: () -> Void
    private let onResume: (CreationDraftSummary) -> Void
    private let onOpenStory: (String) -> Void
    private let onOpenSubmission: (String) -> Void

    public init(
        store: StudioStore,
        refreshToken: Int,
        onCreate: @escaping () -> Void,
        onResume: @escaping (CreationDraftSummary) -> Void,
        onOpenStory: @escaping (String) -> Void,
        onOpenSubmission: @escaping (String) -> Void
    ) {
        _store = State(wrappedValue: store)
        self.refreshToken = refreshToken
        self.onCreate = onCreate
        self.onResume = onResume
        self.onOpenStory = onOpenStory
        self.onOpenSubmission = onOpenSubmission
    }

    public var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.colors.surface)
            .overlay(alignment: .bottomTrailing) {
                if store.state.showsCreateButton {
                    StudioCreateButton(isExpanded: isAtTop || store.state.content != .list) {
                        store.send(.createTapped)
                    }
                    .padding(theme.spacing.gutter)
                }
            }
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

    @ViewBuilder
    private var content: some View {
        switch store.state.content {
        case .loading:
            ManyakSkeleton {
                VStack(spacing: 0) {
                    ForEach(0..<5, id: \.self) { _ in StudioSkeletonCard() }
                    Spacer(minLength: 0)
                }
            }
            .accessibilityElement()
            .accessibilityLabel(StudioText.loading)
        case .failed:
            ManyakLoadFailedView(message: StoryText.loadFailed) { store.send(.retry) }
                .padding(.horizontal, theme.spacing.gutter)
        case .empty:
            Text(StudioText.empty)
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.textSubtle)
                .multilineTextAlignment(.center)
                .padding(.horizontal, theme.spacing.gutter)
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
                        .padding(.horizontal, theme.spacing.gutter)
                        .padding(.vertical, theme.spacing.block)
                }
            }
            // 오른쪽 아래 제작 버튼이 마지막 카드를 가리지 않게 버튼 높이만큼 비웁니다.
            .padding(.bottom, theme.sizes.control + theme.spacing.gutter * 2)
        }
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top <= 1
        } action: { _, atTop in
            isAtTop = atTop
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

/// 탭 바 위 오른쪽 아래의 제작 버튼입니다. 목록 맨 위에서만 라벨을 펼칩니다. 접근 가능한 이름은 늘 라벨과 같습니다.
struct StudioCreateButton: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let isExpanded: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: theme.spacing.compact) {
                Image(ManyakIcon.add)
                    .resizable()
                    .frame(width: theme.sizes.icon, height: theme.sizes.icon)
                if isExpanded {
                    Text(StudioText.createStoryShort)
                        .manyakTextStyle(theme.typography.labelLarge)
                        .lineLimit(1)
                        .transition(.opacity)
                }
            }
            .foregroundStyle(theme.colors.textInverse)
            .padding(.horizontal, theme.spacing.gutter)
            .frame(minWidth: theme.sizes.control, minHeight: theme.sizes.control)
            .background(theme.colors.brand, in: theme.shapes.pill)
            .contentShape(theme.shapes.pill)
        }
        .buttonStyle(.manyakPressedOverlay(theme.shapes.pill))
        .animation(
            reduceMotion ? nil : .easeInOut(duration: Double(theme.motion.elementEnterMillis) / 1000),
            value: isExpanded
        )
        .accessibilityLabel(StudioText.createStoryShort)
    }
}
