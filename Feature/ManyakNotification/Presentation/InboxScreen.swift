import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 회원 알림함입니다. 소식과 활동 세그먼트 컨트롤, 헤더 오른쪽 더보기 메뉴의 모두 읽음과 알림 설정을 둡니다.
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
                InboxMoreMenu(
                    canReadAll: store.state.canReadAll,
                    onReadAll: { store.send(.readAll) },
                    onOpenSettings: onOpenSettings
                )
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
        VStack(spacing: 0) {
            // 목록 위에 고정합니다. 목록이 아래로 지나가게 두면 반투명한 컨트롤 뒤로 글자가 비칩니다.
            InboxCategoryPicker(selected: state.category, unread: state.unread, onSelect: onSelect)
                .padding(.horizontal, theme.spacing.gutter)
                .padding(.vertical, theme.spacing.compact)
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
                            Button {
                                onMarkRead(item)
                            } label: {
                                Label {
                                    Text(InboxText.markRead)
                                } icon: {
                                    Image(ManyakIcon.check)
                                }
                            }
                            .tint(theme.colors.backgroundBrandBold)
                        }
                    }
                    .onAppear {
                        if category == state.category, item.id == page.items.last?.id { onReachEnd() }
                    }
            }
            if page.isLoadingMore {
                ManyakProgressView()
                    .frame(maxWidth: .infinity)
                    .manyakFeedRow(separator: .hidden)
            } else if page.loadMoreFailed {
                ManyakLoadMoreRetry(onRetry: onRetryMore)
                    .manyakFeedRow(separator: .hidden)
            }
        }
        .manyakFeedList()
        .manyakRefreshable(action: onRefresh)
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
        Picker(InboxText.title, selection: Binding(get: { selected }, set: onSelect)) {
            ForEach(NotificationCategory.allCases, id: \.self) { category in
                Text(InboxText.category(category))
                    .accessibilityLabel(accessibilityName(category))
                    .tag(category)
            }
        }
        .pickerStyle(.segmented)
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

/// 헤더 오른쪽 더보기 메뉴입니다. 목록을 바꾸는 모두 읽음과 다른 화면으로 가는 알림 설정을 구역으로 나눕니다.
private struct InboxMoreMenu: View {
    @Environment(\.manyakTheme) private var theme

    let canReadAll: Bool
    let onReadAll: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        Menu {
            Button(action: onReadAll) {
                Label {
                    Text(InboxText.readAll)
                } icon: {
                    Image(ManyakIcon.check)
                }
            }
            .disabled(!canReadAll)
            Section {
                Button(action: onOpenSettings) {
                    Label {
                        Text(InboxText.settings)
                    } icon: {
                        Image(ManyakIcon.gear)
                    }
                }
            }
        } label: {
            Image(ManyakIcon.moreHorizontal)
                .resizable()
                .frame(width: theme.sizes.toolbarIcon, height: theme.sizes.toolbarIcon)
                .foregroundStyle(theme.colors.text)
        }
        .accessibilityLabel(InboxText.more)
    }
}

private struct InboxRow: View {
    @Environment(\.manyakTheme) private var theme

    let item: InboxNotification
    let now: Date
    let onTap: () -> Void

    var body: some View {
        // 기본 스타일이라 시스템 목록이 행 전체의 눌림을 줍니다.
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
            .contentShape(Rectangle())
        }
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
