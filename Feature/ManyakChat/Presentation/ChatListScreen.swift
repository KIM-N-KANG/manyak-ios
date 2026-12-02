import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 채팅 탭 루트의 채팅 목록입니다. 탭 루트 헤더와 종 버튼은 앱이 붙입니다.
public struct ChatListScreen: View {
    @Environment(\.manyakToast) private var toast
    @Environment(\.scenePhase) private var scenePhase
    @State private var store: ChatListStore
    private let now: () -> Date
    private let onOpenChat: (String) -> Void

    public init(store: ChatListStore, now: @escaping () -> Date = Date.init, onOpenChat: @escaping (String) -> Void) {
        _store = State(wrappedValue: store)
        self.now = now
        self.onOpenChat = onOpenChat
    }

    public var body: some View {
        ChatListContentView(
            state: store.state,
            now: now(),
            onOpen: { store.send(.open(chatId: $0.id, position: $1)) },
            onShown: { store.send(.cardShown(chatId: $0.id, position: $1)) },
            onRetry: { store.send(.retry) },
            onRefresh: { [store] in await pullToRefresh(store) }
        )
        .onAppear { store.send(.appeared) }
        .onDisappear { store.send(.disappeared) }
        .onChange(of: scenePhase) { _, phase in store.send(.foregroundChanged(isActive: phase == .active)) }
        .task {
            for await effect in store.effects() {
                switch effect {
                case .openChat(let chatId): onOpenChat(chatId)
                case .refreshFailed: toast?.show(StoryText.refreshFailed, length: .short)
                }
            }
        }
    }
}

/// 새로고침 표시자는 이번 새로고침이 끝날 때까지 둡니다.
@MainActor
private func pullToRefresh(_ store: ChatListStore) async {
    let finished = store.state.finishedRefreshes
    store.send(.pullToRefresh)
    for await done in Observations({ store.state.finishedRefreshes > finished }) where done {
        return
    }
}

/// 상태만으로 그리는 목록 본문입니다.
struct ChatListContentView: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let state: ChatListState
    let now: Date
    let onOpen: (ChatSummary, Int) -> Void
    let onShown: (ChatSummary, Int) -> Void
    let onRetry: () -> Void
    let onRefresh: @Sendable () async -> Void

    var body: some View {
        Group {
            switch state.content {
            case .loading:
                ChatListSkeleton()
            case .failed:
                ManyakLoadFailedView(message: ChatText.loadError, retryTitle: ChatText.retry, onRetry: onRetry)
            case .empty:
                ManyakContentUnavailableView(ChatListText.empty)
            case .list:
                list
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.surface)
    }

    private var list: some View {
        List {
            ForEach(Array(state.chats.enumerated()), id: \.element.id) { position, chat in
                ChatListCard(chat: chat, now: now) { onOpen(chat, position) }
                    .manyakImpression(id: chat.id) { onShown(chat, position) }
                    .manyakFeedRow()
            }
        }
        .manyakFeedList()
        .contentMargins(.bottom, theme.spacing.compact, for: .scrollContent)
        // 서버 순서가 바뀌면 카드가 새 자리로 옮겨 갑니다. 동작 줄이기에서는 옮기지 않고 바꿉니다.
        .animation(reduceMotion ? nil : .default, value: state.chats.map(\.id))
        .manyakRefreshable(action: onRefresh)
    }
}

/// 표지, 스토리 제목, 마지막 장면과 턴 수, 활동 시각입니다. 카드 전체가 채팅방으로 갑니다.
struct ChatListCard: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let chat: ChatSummary
    let now: Date
    let onTap: () -> Void

    var body: some View {
        // 접근성 글자 크기에서는 제목과 미리보기를 줄이지 않고 카드를 늘립니다.
        let lineLimit = dynamicTypeSize.isAccessibilitySize ? nil : 1
        // 기본 스타일이라 시스템 목록이 행 전체의 눌림을 줍니다.
        Button(action: onTap) {
            ChatListCardLayout {
                ChatListCover(url: chat.thumbnailURL)
            } top: {
                Text(chat.storyTitle ?? ChatText.deletedStory)
                    .manyakTextStyle(theme.typography.bodyLargeStrong)
                    .foregroundStyle(chat.storyTitle == nil ? theme.colors.textSubtlest : theme.colors.text)
                    .lineLimit(lineLimit)
                Text(chat.lastStoryPreview ?? ChatListText.emptyPreview)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(chat.lastStoryPreview == nil ? theme.colors.textSubtlest : theme.colors.textSubtle)
                    .lineLimit(lineLimit)
            } meta: {
                let turns = chat.turnCount.formatted(.number)
                ChatListMetaChip(icon: .commentDots, text: turns, accessibilityText: ChatListText.turnCount(turns))
                if let updatedAt = chat.updatedAt {
                    let time = ManyakRelativeTime(at: updatedAt, now: now).text
                    ChatListMetaChip(icon: .calendar, text: time, accessibilityText: ChatListText.updatedAt(time))
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .combine)
    }
}

/// 표지 옆 글 영역입니다. 글 영역은 표지 높이를 최소로 잡고 메타 줄을 아래 끝에 둡니다. 큰 글자에서는 표지보다 길어집니다.
struct ChatListCardLayout<Cover: View, Top: View, Meta: View>: View {
    @Environment(\.manyakTheme) private var theme

    @ViewBuilder let cover: Cover
    @ViewBuilder let top: Top
    @ViewBuilder let meta: Meta

    var body: some View {
        let coverWidth = theme.sizes.chatListCoverWidth
        HStack(alignment: .top, spacing: theme.spacing.gutter) {
            cover
                .frame(width: coverWidth, height: coverWidth * 4 / 3)
                .clipShape(theme.shapes.thumbnail)
                .overlay {
                    theme.shapes.thumbnail.strokeBorder(theme.colors.border, lineWidth: theme.sizes.borderWidth)
                }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: theme.spacing.inline) { top }
                Spacer(minLength: theme.spacing.compact)
                HStack(spacing: theme.spacing.compact) { meta }
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.vertical, theme.spacing.hairline)
            .frame(maxWidth: .infinity, minHeight: coverWidth * 4 / 3, alignment: .topLeading)
        }
    }
}

/// 원격 표지입니다. 없거나 불러오기 전에는 기본 심벌을 둡니다.
private struct ChatListCover: View {
    let url: URL?

    var body: some View {
        ZStack {
            ManyakStoryCoverPlaceholder()
            if let url { ManyakRemoteImage(url: url) }
        }
    }
}

/// 아이콘과 짧은 값 하나입니다.
private struct ChatListMetaChip: View {
    @Environment(\.manyakTheme) private var theme

    let icon: ManyakIcon
    let text: String
    let accessibilityText: String

    var body: some View {
        HStack(spacing: theme.spacing.inline) {
            Image(icon)
                .resizable()
                .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodySmall)
            Text(text)
                .manyakTextStyle(theme.typography.bodySmall)
        }
        .foregroundStyle(theme.colors.textSubtle)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }
}

/// 실제 카드와 같은 배치의 골격입니다.
private struct ChatListSkeleton: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        // 골격이 화면보다 길어도 헤더 아래에서 시작하도록 스크롤 안에 둡니다.
        ScrollView {
            ManyakSkeleton {
                VStack(spacing: 0) {
                    ForEach(0..<8, id: \.self) { _ in
                        ChatListCardLayout {
                            ManyakSkeletonBlock(shape: theme.shapes.thumbnail)
                        } top: {
                            // 제목 줄은 미리보기 줄보다 표지 폭만큼 짧게 둡니다.
                            ManyakSkeletonBlock().frame(height: theme.sizes.iconTiny)
                                .padding(.trailing, theme.sizes.chatListCoverWidth)
                            ManyakSkeletonBlock().frame(height: theme.sizes.iconTiny)
                        } meta: {
                            ManyakSkeletonBlock().frame(
                                width: theme.sizes.chatListCoverWidth,
                                height: theme.sizes.iconTiny
                            )
                        }
                        .padding(.horizontal, theme.spacing.gutter)
                        .padding(.vertical, theme.spacing.component)
                    }
                }
            }
        }
        .scrollDisabled(true)
        .accessibilityElement()
        .accessibilityLabel(ChatListText.loading)
    }
}
