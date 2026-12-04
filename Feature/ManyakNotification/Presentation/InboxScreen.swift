import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 회원 알림함입니다. 소식과 활동 세그먼트 컨트롤, 헤더 오른쪽의 모두 읽음과 알림 설정 톱니를 둡니다.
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
            onMarkRead: { store.send(.markRead($0)) },
            onRetry: { store.send(.retry) },
            onReachEnd: { store.send(.reachEnd) },
            onRetryMore: { store.send(.retryMore) },
            onRefresh: { [store] in await pullToRefresh(store) }
        )
        .navigationTitle(InboxText.title)
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ManyakToolbarTextButton(InboxText.readAll) { store.send(.readAll) }
                    .disabled(!store.state.canReadAll)
            }
            // 목록을 바꾸는 동작과 다른 화면으로 가는 동작이라 한 바탕에 묶지 않고 나눕니다.
            ToolbarSpacer(.fixed, placement: .topBarTrailing)
            ToolbarItem(placement: .topBarTrailing) {
                ManyakToolbarButton(.gear, accessibilityName: InboxText.settings, action: onOpenSettings)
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
    let onMarkRead: (InboxNotification) -> Void
    let onRetry: () -> Void
    let onReachEnd: () -> Void
    let onRetryMore: () -> Void
    let onRefresh: @Sendable () async -> Void

    var body: some View {
        // 분류마다 화면을 따로 살려 두어 분류를 오가도 스크롤 위치가 남습니다.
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
        // 세그먼트는 헤더 아래 상단 막대에 두어 헤더와 한 막대로 받칩니다. 스크롤한 목록은 그 뒤로 들어갑니다.
        .manyakTopBar {
            InboxCategoryPicker(selected: state.category, unread: state.unread, onSelect: onSelect)
                .padding(.horizontal, theme.spacing.gutter)
                .padding(.vertical, theme.spacing.compact)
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
        List {
            ForEach(page.items) { item in
                InboxRow(item: item, now: now) { onOpen(item) }
                    .manyakFeedRow()
                    .swipeActions(edge: .leading) {
                        if !item.isRead {
                            ManyakSwipeActionButton(
                                InboxText.markRead,
                                icon: .check,
                                tint: theme.colors.backgroundNeutralBold
                            ) { onMarkRead(item) }
                        }
                    }
                    .onAppear {
                        if category == state.category, item.id == page.items.last?.id { onReachEnd() }
                    }
            }
            if page.isLoadingMore {
                ManyakProgressView()
                    .frame(maxWidth: .infinity)
                    .manyakFeedRow()
            } else if page.loadMoreFailed {
                ManyakLoadMoreRetry(onRetry: onRetryMore)
                    .manyakFeedRow()
            }
        }
        .manyakFeedList()
        .manyakRefreshable(action: onRefresh)
        // 분류마다 스크롤 위치가 따로라 막대 바탕과 구분선도 목록마다 정합니다.
        .manyakTopBarScrollEdge()
    }
}

/// 소식과 활동 세그먼트 컨트롤입니다. 안 읽은 알림이 있는 분류는 칸 오른쪽 끝에 점을 둡니다.
///
/// 시스템 세그먼트 칸에는 색 있는 표시를 넣을 수 없어 같은 폭으로 나눈 칸 위에 점만 겹칩니다.
private struct InboxCategoryPicker: View {
    @Environment(\.manyakTheme) private var theme

    let selected: NotificationCategory
    let unread: UnreadCount
    let onSelect: (NotificationCategory) -> Void

    var body: some View {
        let categories = NotificationCategory.allCases
        ManyakSegmentedControl(
            categories.map {
                ManyakSegment(InboxText.category($0), accessibilityLabel: accessibilityName($0))
            },
            selectedIndex: categories.firstIndex(of: selected) ?? 0
        ) { onSelect(categories[$0]) }
        .overlay {
            HStack(spacing: 0) {
                ForEach(NotificationCategory.allCases, id: \.self) { category in
                    Circle()
                        .fill(theme.colors.backgroundDangerBold)
                        .frame(width: theme.sizes.unreadDotInline, height: theme.sizes.unreadDotInline)
                        .padding(.trailing, theme.spacing.component)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .opacity(hasUnread(category) ? 1 : 0)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func hasUnread(_ category: NotificationCategory) -> Bool {
        unread.count(for: category) > 0
    }

    private func accessibilityName(_ category: NotificationCategory) -> String {
        let name = InboxText.category(category)
        return hasUnread(category) ? "\(name), \(InboxText.unreadTab)" : name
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
                        Text(ManyakRelativeTime(at: createdAt, now: now).text)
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
            .contentShape(Rectangle())
        }
        .buttonStyle(.manyakPressable(Rectangle()))
        .accessibilityElement(children: .combine)
    }
}

private struct InboxEmpty: View {
    let category: NotificationCategory

    var body: some View {
        let text = InboxText.empty(category)
        ManyakContentUnavailableView(text.title, description: text.description)
    }
}

/// 첫 페이지를 기다리는 동안의 골격입니다. 실제 목록과 행에 자리 표시 값을 넣어 그려 불러온 뒤 행이 같은 자리에 놓입니다.
private struct InboxSkeleton: View {
    private static let placeholder = InboxNotification(
        id: "",
        category: .news,
        type: "NOTICE",
        title: "새 스토리가 공개됐어요",
        body: "알림 본문 자리입니다",
        deepLink: nil,
        storyId: nil,
        noticeId: nil,
        noticeTag: nil,
        createdAt: .distantPast,
        isRead: true
    )

    var body: some View {
        ManyakSkeleton {
            List(0..<8, id: \.self) { _ in
                InboxRow(item: Self.placeholder, now: .distantPast) {}
                    .manyakFeedRow()
            }
            .manyakFeedList()
            .manyakSkeletonPlaceholder()
        }
        .accessibilityElement()
        .accessibilityLabel(InboxText.loading)
    }
}

/// 탭 루트 내비게이션 바 오른쪽의 종 버튼입니다. 안 읽은 알림이 있으면 아이콘 오른쪽 위에 점을 둡니다.
public struct NotificationBellButton: View {
    private let hasUnread: Bool
    private let action: () -> Void

    public init(hasUnread: Bool, action: @escaping () -> Void) {
        self.hasUnread = hasUnread
        self.action = action
    }

    public var body: some View {
        ManyakToolbarButton(
            .bell,
            accessibilityName: hasUnread ? InboxText.headerUnread : InboxText.title,
            showsUnreadDot: hasUnread,
            action: action
        )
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
        onMarkRead: { _ in },
        onRetry: {},
        onReachEnd: {},
        onRetryMore: {},
        onRefresh: {}
    )
    .manyakTheme()
}
