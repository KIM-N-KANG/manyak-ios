import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 회원 알림함입니다. 소식과 활동 밑줄 탭, 헤더 오른쪽의 모두 읽음과 알림 설정 톱니를 둡니다.
public struct InboxScreen: View {
    @Environment(\.manyakToast) private var toast
    @State private var store: InboxStore
    private let now: () -> Date
    private let onNavigate: (InboxDestination) -> Void
    private let onOpenSettings: () -> Void

    public init(
        store: InboxStore,
        now: @escaping () -> Date = Date.init,
        onNavigate: @escaping (InboxDestination) -> Void,
        onOpenSettings: @escaping () -> Void
    ) {
        _store = State(wrappedValue: store)
        self.now = now
        self.onNavigate = onNavigate
        self.onOpenSettings = onOpenSettings
    }

    public var body: some View {
        InboxContent(
            state: store.state,
            now: now(),
            onSelect: { store.send(.select($0)) },
            onOpen: { store.send(.open($0)) },
            onRetry: { store.send(.retry) },
            onReachEnd: { store.send(.reachEnd) },
            onRetryMore: { store.send(.retryMore) },
            onRefresh: { [store] in await pullToRefresh(store) }
        )
        .navigationTitle(InboxText.title)
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ManyakTextButton(InboxText.readAll, tone: .subtle) { store.send(.readAll) }
                    .disabled(!store.state.canReadAll)
            }
            ToolbarItem(placement: .topBarTrailing) {
                ManyakIconButton(.gear, accessibilityName: InboxText.settings, action: onOpenSettings)
            }
        }
        .onAppear { store.send(.appeared) }
        .task {
            for await effect in store.effects() {
                switch effect {
                case .navigate(let destination): onNavigate(destination)
                case .readAllFailed: toast?.show(InboxText.readFailed, length: .short)
                case .refreshFailed: toast?.show(StoryText.refreshFailed, length: .short)
                }
            }
        }
    }
}

@MainActor
private func pullToRefresh(_ store: InboxStore) async {
    let finished = store.state.finishedPullToRefreshes
    store.send(.pullToRefresh)
    for await done in Observations({ store.state.finishedPullToRefreshes > finished }) where done {
        return
    }
}

struct InboxContent: View {
    @Environment(\.manyakTheme) private var theme

    let state: InboxState
    let now: Date
    let onSelect: (NotificationCategory) -> Void
    let onOpen: (InboxNotification) -> Void
    let onRetry: () -> Void
    let onReachEnd: () -> Void
    let onRetryMore: () -> Void
    let onRefresh: @Sendable () async -> Void

    var body: some View {
        VStack(spacing: 0) {
            InboxTabBar(selected: state.category, unread: state.unread, onSelect: onSelect)
            Rectangle()
                .fill(theme.colors.border)
                .frame(height: theme.sizes.borderWidth)
            // 분류마다 화면을 따로 살려 두어 탭을 오가도 스크롤 위치가 남습니다.
            ZStack {
                ForEach(NotificationCategory.allCases, id: \.self) { category in
                    let isSelected = category == state.category
                    if isSelected || state.page(category).load != .idle {
                        page(category, state.page(category))
                            .opacity(isSelected ? 1 : 0)
                            .allowsHitTesting(isSelected)
                            .accessibilityHidden(!isSelected)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(theme.colors.surface)
    }

    @ViewBuilder
    private func page(_ category: NotificationCategory, _ page: InboxPageState) -> some View {
        switch page.load {
        case .idle,
            .loading where page.items.isEmpty:
            InboxSkeleton()
        case .failed:
            ManyakLoadFailedView(message: InboxText.loadFailed, onRetry: onRetry)
        default:
            if page.items.isEmpty {
                InboxEmpty(category: category)
            } else {
                list(category, page)
            }
        }
    }

    private func list(_ category: NotificationCategory, _ page: InboxPageState) -> some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(page.items) { item in
                    InboxRow(item: item, now: now) { onOpen(item) }
                        .onAppear {
                            if category == state.category, item.id == page.items.last?.id { onReachEnd() }
                        }
                }
                if page.isLoadingMore {
                    ManyakProgressView()
                        .padding(.vertical, theme.spacing.component)
                } else if page.loadMoreFailed {
                    ManyakLoadMoreRetry(onRetry: onRetryMore)
                }
            }
            .padding(.vertical, theme.spacing.compact)
        }
        .manyakRefreshable(action: onRefresh)
    }
}

/// 소식과 활동 밑줄 탭입니다. 안 읽은 알림이 있는 탭은 라벨 오른쪽 위에 점을 둡니다.
private struct InboxTabBar: View {
    @Environment(\.manyakTheme) private var theme

    let selected: NotificationCategory
    let unread: UnreadCount
    let onSelect: (NotificationCategory) -> Void

    var body: some View {
        HStack(spacing: 0) {
            ForEach(NotificationCategory.allCases, id: \.self) { category in
                let isSelected = category == selected
                let hasUnread = unread.count(for: category) > 0
                Button {
                    onSelect(category)
                } label: {
                    Text(InboxText.category(category))
                        .manyakTextStyle(theme.typography.labelLarge)
                        .foregroundStyle(isSelected ? theme.colors.text : theme.colors.textSubtle)
                        .overlay(alignment: .topTrailing) {
                            if hasUnread {
                                Circle()
                                    .fill(theme.colors.backgroundDangerBold)
                                    .frame(width: theme.sizes.unreadDotInline, height: theme.sizes.unreadDotInline)
                                    .offset(x: theme.sizes.unreadDotInline, y: -theme.sizes.unreadDotInline / 2)
                            }
                        }
                        .padding(.vertical, theme.spacing.compact)
                        .frame(maxWidth: .infinity, minHeight: theme.sizes.minimumTouchTarget)
                        .overlay(alignment: .bottom) {
                            if isSelected {
                                Rectangle()
                                    .fill(theme.colors.text)
                                    .frame(height: theme.sizes.underlineTabIndicator)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityValue(hasUnread ? InboxText.unreadTab : "")
            }
        }
    }
}

private struct InboxRow: View {
    @Environment(\.manyakTheme) private var theme

    let item: InboxNotification
    let now: Date
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: theme.spacing.inline) {
                HStack {
                    if let label = InboxText.label(type: item.type, noticeTag: item.noticeTag) {
                        Text(label)
                            .manyakTextStyle(theme.typography.labelSmall)
                            .foregroundStyle(theme.colors.textSubtlest)
                    }
                    Spacer(minLength: theme.spacing.inline)
                    if let createdAt = item.createdAt {
                        Text(InboxRelativeTime(at: createdAt, now: now).text)
                            .manyakTextStyle(theme.typography.labelSmall)
                            .foregroundStyle(theme.colors.textSubtlest)
                    }
                }
                HStack(spacing: theme.spacing.inline) {
                    Text(item.title)
                        .manyakTextStyle(item.isRead ? theme.typography.bodyLarge : theme.typography.bodyLargeStrong)
                        .foregroundStyle(item.isRead ? theme.colors.textSubtle : theme.colors.text)
                        .lineLimit(1)
                    if !item.isRead {
                        Circle()
                            .fill(theme.colors.backgroundDangerBold)
                            .frame(width: theme.sizes.unreadDotInline, height: theme.sizes.unreadDotInline)
                            .accessibilityLabel(InboxText.unread)
                    }
                }
                if !item.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(verbatim: item.body)
                        .manyakTextStyle(theme.typography.bodyMedium)
                        .foregroundStyle(item.isRead ? theme.colors.textSubtlest : theme.colors.textSubtle)
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.vertical, theme.spacing.component)
            .contentShape(Rectangle())
        }
        .buttonStyle(.manyakPressedOverlay(Rectangle()))
        .accessibilityElement(children: .combine)
    }
}

private struct InboxEmpty: View {
    @Environment(\.manyakTheme) private var theme

    let category: NotificationCategory

    var body: some View {
        let text = InboxText.empty(category)
        VStack(spacing: theme.spacing.inline) {
            Text(text.title)
                .manyakTextStyle(theme.typography.bodyLargeStrong)
                .foregroundStyle(theme.colors.textSubtle)
            Text(text.description)
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.textSubtlest)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, theme.spacing.gutter)
    }
}

private struct InboxSkeleton: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        ManyakSkeleton {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(0..<6, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: theme.spacing.inline) {
                        ForEach(Array([0.3, 0.8, 1.0].enumerated()), id: \.offset) { _, fraction in
                            ManyakSkeletonBlock()
                                .frame(height: theme.sizes.iconTiny)
                                .containerRelativeFrame(.horizontal) { width, _ in width * fraction }
                        }
                    }
                    .padding(.horizontal, theme.spacing.gutter)
                    .padding(.vertical, theme.spacing.component)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .accessibilityElement()
        .accessibilityLabel(InboxText.loading)
    }
}

/// 홈, 채팅과 제작 탭 루트 헤더 오른쪽의 종 버튼입니다. 안 읽은 알림이 있으면 오른쪽 위에 점을 둡니다.
public struct NotificationBellButton: View {
    @Environment(\.manyakTheme) private var theme

    private let hasUnread: Bool
    private let action: () -> Void

    public init(hasUnread: Bool, action: @escaping () -> Void) {
        self.hasUnread = hasUnread
        self.action = action
    }

    public var body: some View {
        ManyakIconButton(.bell, accessibilityName: hasUnread ? InboxText.headerUnread : InboxText.title, action: action)
            .overlay(alignment: .topTrailing) {
                if hasUnread {
                    Circle()
                        .fill(theme.colors.backgroundDangerBold)
                        .frame(width: theme.sizes.unreadDot, height: theme.sizes.unreadDot)
                        .overlay(Circle().stroke(theme.colors.surface, lineWidth: theme.sizes.borderWidth))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }
}

#Preview {
    var state = InboxState()
    state.pages[.news] = InboxPageState(
        load: .loaded,
        items: [
            InboxNotification(
                id: "a1",
                category: .news,
                type: "NOTICE",
                title: "서비스 점검 안내",
                body: "오전 2시부터 4시까지 점검해요",
                deepLink: nil,
                storyId: nil,
                noticeId: "n1",
                noticeTag: "MAINTENANCE",
                createdAt: .now.addingTimeInterval(-3_300),
                isRead: false
            )
        ]
    )
    state.unread = UnreadCount(total: 1, news: 1, activity: 0)
    return InboxContent(
        state: state,
        now: .now,
        onSelect: { _ in },
        onOpen: { _ in },
        onRetry: {},
        onReachEnd: {},
        onRetryMore: {},
        onRefresh: {}
    )
    .manyakTheme()
}
