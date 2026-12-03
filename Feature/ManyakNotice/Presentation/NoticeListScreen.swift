import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 공지 목록입니다. 게시 최신순이고 끝에 가까워지면 다음 페이지를 이어 붙입니다.
///
/// 새 공지는 굵은 제목과 제목 뒤 빨간 점입니다. 읽음은 상세가 기록하고 목록은 기록을 비춰 돌아오면 그 줄의 점만 끕니다.
public struct NoticeListScreen: View {
    @Environment(\.manyakToast) private var toast
    @State private var store: NoticeListStore
    private let record: NoticeReadRecord
    private let now: () -> Date
    private let onOpenNotice: (String) -> Void

    public init(
        store: NoticeListStore,
        record: NoticeReadRecord,
        now: @escaping () -> Date = Date.init,
        onOpenNotice: @escaping (String) -> Void
    ) {
        _store = State(wrappedValue: store)
        self.record = record
        self.now = now
        self.onOpenNotice = onOpenNotice
    }

    public var body: some View {
        NoticeListContent(
            state: store.state,
            readIds: Set(record.readIds),
            now: now(),
            onOpen: onOpenNotice,
            onRetry: { store.send(.retry) },
            onReachEnd: { store.send(.reachEnd) },
            onRetryMore: { store.send(.retryMore) },
            onRefresh: { [store] in await pullToRefresh(store) }
        )
        .navigationTitle(NoticeText.title)
        .toolbarTitleDisplayMode(.inline)
        .onAppear { store.send(.appeared) }
        .task {
            for await effect in store.effects() {
                switch effect {
                case .refreshFailed: toast?.show(StoryText.refreshFailed, length: .short)
                }
            }
        }
    }
}

@MainActor
private func pullToRefresh(_ store: NoticeListStore) async {
    let finished = store.state.finishedPullToRefreshes
    store.send(.pullToRefresh)
    for await done in Observations({ store.state.finishedPullToRefreshes > finished }) where done {
        return
    }
}

struct NoticeListContent: View {
    @Environment(\.manyakTheme) private var theme

    let state: NoticeListState
    let readIds: Set<String>
    let now: Date
    let onOpen: (String) -> Void
    let onRetry: () -> Void
    let onReachEnd: () -> Void
    let onRetryMore: () -> Void
    let onRefresh: @Sendable () async -> Void

    var body: some View {
        Group {
            switch state.load {
            case .loading:
                NoticeListSkeleton()
            case .failed:
                ManyakLoadFailedView(message: NoticeText.loadFailed, onRetry: onRetry)
            case .loaded where state.notices.isEmpty:
                ManyakContentUnavailableView(NoticeText.empty)
            case .loaded:
                list
            }
        }
        .background(theme.colors.surface)
    }

    private var list: some View {
        List {
            ForEach(Array(state.notices.enumerated()), id: \.element.id) { index, notice in
                NoticeRow(notice: notice, isUnread: notice.isUnread(readIds: readIds, now: now)) {
                    onOpen(notice.id)
                }
                .manyakFeedRow()
                .onAppear {
                    // 끝 세 줄 앞에 닿으면 다음 페이지를 미리 읽습니다.
                    if index >= state.notices.count - 4 { onReachEnd() }
                }
            }
            if state.isLoadingMore {
                ManyakProgressView()
                    .frame(maxWidth: .infinity)
                    .manyakFeedRow()
            } else if state.loadMoreFailed {
                ManyakLoadMoreRetry(onRetry: onRetryMore)
                    .manyakFeedRow()
            }
        }
        .manyakFeedList()
        .manyakRefreshable(action: onRefresh)
    }
}

private struct NoticeRow: View {
    @Environment(\.manyakTheme) private var theme

    let notice: NoticeSummary
    let isUnread: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: theme.spacing.inline) {
                if let tag = notice.tag {
                    NoticeTagBadge(tag: tag, isLarge: false)
                }
                NoticeTitleLine(title: notice.title, isUnread: isUnread)
                if let publishedAt = notice.publishedAt {
                    Text(SeoulDate.dayString(from: publishedAt))
                        .manyakTextStyle(theme.typography.bodySmall)
                        .foregroundStyle(theme.colors.textSubtle)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.manyakPressable(Rectangle()))
        .accessibilityElement(children: .combine)
    }
}

/// 한 줄 제목과 제목 뒤 안 읽음 점입니다. 점은 제목과 별도 요소라 말줄임에 잘리지 않습니다.
private struct NoticeTitleLine: View {
    @Environment(\.manyakTheme) private var theme

    let title: String
    let isUnread: Bool

    var body: some View {
        HStack(spacing: theme.spacing.inline) {
            Text(title)
                .manyakTextStyle(isUnread ? theme.typography.bodyLargeStrong : theme.typography.bodyLarge)
                .foregroundStyle(theme.colors.text)
                .lineLimit(1)
            if isUnread {
                Circle()
                    .fill(theme.colors.backgroundDangerBold)
                    .frame(width: theme.sizes.unreadDotInline, height: theme.sizes.unreadDotInline)
                    .accessibilityLabel(NoticeText.newBadge)
            }
        }
    }
}

/// 첫 페이지를 기다리는 동안의 골격입니다. 실제 목록에 행과 같은 배치의 자리 표시 값을 넣어 그려 불러온 뒤 행이 같은
/// 자리에 놓입니다. 공지는 대부분 태그가 있어 태그 배지 자리를 둡니다.
private struct NoticeListSkeleton: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        ManyakSkeleton {
            List(0..<8, id: \.self) { _ in
                VStack(alignment: .leading, spacing: theme.spacing.inline) {
                    NoticeTagBadge(tag: .update, isLarge: false)
                        .manyakSkeletonShape(theme.shapes.pill)
                    NoticeTitleLine(title: "공지 제목 자리입니다", isUnread: false)
                    Text(verbatim: "2026. 1. 1.")
                        .manyakTextStyle(theme.typography.bodySmall)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .manyakFeedRow()
            }
            .manyakFeedList()
            .manyakSkeletonPlaceholder()
        }
        .accessibilityElement()
        .accessibilityLabel(NoticeText.loading)
    }
}

/// 공지 태그 배지입니다. 점검만 주의색이고 나머지는 보조 배지입니다.
struct NoticeTagBadge: View {
    @Environment(\.manyakTheme) private var theme

    let tag: NoticeTag
    let isLarge: Bool

    var body: some View {
        Text(NoticeText.tag(tag))
            .manyakTextStyle(isLarge ? theme.typography.labelLarge : theme.typography.labelSmall)
            .foregroundStyle(tag == .maintenance ? theme.colors.textWarning : theme.colors.textSubtle)
            .padding(.horizontal, theme.spacing.dense)
            .padding(.vertical, theme.spacing.hairline)
            .background(
                tag == .maintenance ? theme.colors.backgroundWarningSubtle : theme.colors.backgroundNeutral,
                in: theme.shapes.pill
            )
    }
}

#Preview {
    var state = NoticeListState()
    state.load = .loaded
    state.notices = [
        NoticeSummary(id: "n1", title: "서비스 점검 안내", tag: .maintenance, publishedAt: .now),
        NoticeSummary(
            id: "n2",
            title: "새 기능 소개",
            tag: .update,
            publishedAt: .now.addingTimeInterval(-40 * 24 * 60 * 60)
        ),
    ]
    return NoticeListContent(
        state: state,
        readIds: [],
        now: .now,
        onOpen: { _ in },
        onRetry: {},
        onReachEnd: {},
        onRetryMore: {},
        onRefresh: {}
    )
    .manyakTheme()
}
