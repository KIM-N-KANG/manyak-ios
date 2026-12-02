import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 제작 탭 목록 본문입니다. 카드 모양은 그대로 두고 시스템 목록에 올려 밀어서 삭제와 길게 누른 메뉴를 줍니다.
struct StudioListView: View {
    @Environment(\.manyakTheme) private var theme

    let state: StudioState
    let send: (StudioIntent) -> Void
    let openOptions: (StudioCard) -> Void

    var body: some View {
        List {
            if state.progressCount > 0 {
                StudioSectionHeader(
                    title: StudioText.sectionProgress,
                    count: state.progressCount,
                    topSpacing: theme.spacing.compact
                )
                .studioListRow()
                ForEach(state.drafts) { draft in
                    let card = StudioCard.draft(draft)
                    StudioDraftCard(
                        draft: draft,
                        isDeleting: state.deletingCardId == card.id,
                        onResume: { send(.resumeTapped(draft)) },
                        onOptions: { openOptions(card) }
                    )
                    .studioCardActions(card, state: state, choose: choose)
                }
                ForEach(state.submissions) { submission in
                    let card = StudioCard.submission(submission)
                    StudioSubmissionCard(
                        submission: submission,
                        isDeleting: state.deletingCardId == card.id,
                        onEdit: { choose(card, .edit) },
                        onOptions: { openOptions(card) }
                    )
                    .studioCardActions(card, state: state, choose: choose)
                }
            }
            if state.storyCount > 0 {
                StudioSectionHeader(
                    title: StudioText.sectionStories,
                    count: state.storyCount,
                    topSpacing: state.progressCount > 0 ? theme.spacing.section : theme.spacing.compact
                )
                .studioListRow()
            }
            ForEach(state.completions) { request in
                StudioCompletionCard(
                    request: request,
                    onOpenStory: { send(.completedStoryTapped(storyId: $0)) }
                )
                .studioListRow()
            }
            if state.isListLoading {
                ManyakSkeleton {
                    VStack(spacing: 0) { ForEach(0..<5, id: \.self) { _ in StudioSkeletonCard() } }
                }
                .studioListRow()
            } else {
                ForEach(Array(state.stories.enumerated()), id: \.element.id) { position, story in
                    let card = StudioCard.story(story)
                    TimelineView(.periodic(from: .now, by: 60)) { timeline in
                        StudioStoryCard(
                            story: story,
                            now: timeline.date,
                            isDeleting: state.deletingCardId == card.id,
                            onTap: { send(.storyTapped(storyId: story.id, position: position)) },
                            onOptions: { openOptions(card) }
                        )
                    }
                    .manyakImpression(id: story.id) { send(.storyShown(storyId: story.id, position: position)) }
                    .studioCardActions(card, state: state, choose: choose)
                }
            }
            if state.loadFailed && !state.isListLoading {
                ManyakLoadFailedView(message: StoryText.loadFailed) { send(.retry) }
                    .padding(.vertical, theme.spacing.block)
                    .studioListRow()
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 0)
        .background(theme.colors.surface)
    }

    private func choose(_ card: StudioCard, _ option: StudioCardOption) {
        send(.card(.choose(card, option)))
    }
}

extension View {
    /// 카드가 여백과 바탕을 직접 그리므로 목록 행의 여백과 구분선을 두지 않습니다.
    fileprivate func studioListRow() -> some View {
        modifier(StudioListRow())
    }

    /// 길게 누른 메뉴와 뒤쪽으로 밀면 나오는 삭제입니다. 항목과 순서는 옵션 시트와 같습니다.
    fileprivate func studioCardActions(
        _ card: StudioCard,
        state: StudioState,
        choose: @escaping (StudioCard, StudioCardOption) -> Void
    ) -> some View {
        modifier(StudioCardActions(card: card, state: state, choose: choose))
    }
}

private struct StudioListRow: ViewModifier {
    @Environment(\.manyakTheme) private var theme

    func body(content: Content) -> some View {
        content
            .listRowInsets(EdgeInsets())
            .listRowBackground(theme.colors.surface)
            .listRowSeparator(.hidden)
    }
}

private struct StudioCardActions: ViewModifier {
    @Environment(\.manyakTheme) private var theme

    let card: StudioCard
    let state: StudioState
    let choose: (StudioCard, StudioCardOption) -> Void

    func body(content: Content) -> some View {
        let isDeleting = state.deletingCardId == card.id
        let anyDeleting = state.deletingCardId != nil
        content
            // 지우는 중인 카드는 길게 눌러도 메뉴를 열지 않습니다.
            .contextMenu {
                ForEach(isDeleting ? [] : card.options, id: \.self) { option in
                    let button = Button(role: option == .delete ? .destructive : nil) {
                        choose(card, option)
                    } label: {
                        Label {
                            Text(card.label(for: option))
                        } icon: {
                            Image(option.icon)
                        }
                    }
                    .disabled(option == .delete && anyDeleting)
                    if option == .delete { Section { button } } else { button }
                }
            }
            // 길게 누른 메뉴의 아이콘이 앱 강조색(초록)으로 칠해지지 않게 글자색을 줍니다.
            .tint(theme.colors.text)
            // 확인 알림창을 거치므로 끝까지 밀어 바로 지우지 않습니다. 파괴 역할을 주면 확인 전에 행이 사라져 보입니다.
            // 한 번에 한 카드만 지우므로 지우는 동안에는 밀어도 반응하지 않습니다.
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                if !anyDeleting {
                    Button {
                        choose(card, .delete)
                    } label: {
                        Label {
                            Text(card.label(for: .delete))
                        } icon: {
                            Image(ManyakIcon.delete)
                        }
                    }
                    .tint(theme.colors.backgroundDangerBold)
                }
            }
            .studioListRow()
    }
}
