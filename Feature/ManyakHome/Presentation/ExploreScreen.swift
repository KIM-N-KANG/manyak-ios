import ManyakAnalytics
import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 탐색 탭 루트입니다. 공개 스토리 표지를 두 열로 붙여 서버가 섞은 순서로 끝까지 넘겨 봅니다.
///
/// 앱이 정한 진입 번호가 바뀔 때만 새로 섞고 맨 위로 올라갑니다. 상세에서 돌아오거나 테마와 글자 크기를 바꿔도
/// 보던 순서와 위치를 둡니다. 탭 루트 헤더는 앱이 붙입니다.
public struct ExploreScreen: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakToast) private var toast
    @State private var store: ExploreStore
    @State private var position = ScrollPosition(edge: .top)
    private let entry: Int
    private let onOpenStory: (String) -> Void
    private let onOpenSearch: () -> Void

    /// - Parameters:
    ///   - entry: 탐색 진입 번호입니다. 앱이 다른 탭에서 루트인 탐색 탭으로 들어올 때만 올립니다.
    public init(
        store: ExploreStore,
        entry: Int,
        onOpenStory: @escaping (String) -> Void,
        onOpenSearch: @escaping () -> Void
    ) {
        _store = State(wrappedValue: store)
        self.entry = entry
        self.onOpenStory = onOpenStory
        self.onOpenSearch = onOpenSearch
    }

    public var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.colors.surface)
            .toolbar {
                // 알림 버튼이 생기면 그 바로 왼쪽에 둡니다.
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onOpenSearch) {
                        Image(ManyakIcon.search)
                            .resizable()
                            .frame(width: theme.sizes.tabIcon, height: theme.sizes.tabIcon)
                            .foregroundStyle(theme.colors.text)
                    }
                    .accessibilityLabel(HomeText.searchLabel)
                }
            }
            .onChange(of: entry, initial: true) { old, new in
                if old != new { position.scrollTo(edge: .top) }
                store.send(.entered(new))
            }
            .task {
                for await effect in store.effects() {
                    switch effect {
                    case .openStory(let storyId): onOpenStory(storyId)
                    case .refreshFailed: toast?.show(StoryText.refreshFailed, length: .short)
                    }
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        let state = store.state
        switch state.content {
        case .loading:
            StoryTileGridSkeleton()
        case .failed:
            ManyakLoadFailedView(message: StoryText.loadFailed) { store.send(.retry) }
        case .empty:
            Text(HomeText.storiesEmpty)
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.textSubtle)
        case .grid:
            ScrollView {
                StoryTileGrid(
                    stories: state.items,
                    trailingSkeletonCount: state.trailingSkeletonCount,
                    loadMoreFailed: state.more == .failed,
                    onItemAppeared: { store.send(.itemAppeared(index: $0)) },
                    onImpressed: { store.send(.storyImpressed(storyId: $0.id, position: $1)) },
                    onTap: { store.send(.storyTapped(storyId: $0.id, position: $1)) },
                    onRetryMore: { store.send(.retryMore) }
                )
            }
            .scrollPosition($position)
            .manyakRefreshable { [store] in await pullToRefresh(store) }
        }
    }
}

/// 당겨서 새로고침 표시자는 그 뒤에 시작한 첫 페이지 요청이 끝날 때까지 둡니다.
@MainActor
private func pullToRefresh(_ store: ExploreStore) async {
    let completions = store.state.firstPageCompletions
    store.send(.pullToRefresh)
    for await done in Observations({ store.state.firstPageCompletions > completions }) where done {
        return
    }
}

#if DEBUG
    private struct PreviewExplorePages: ExploreStoryPages {
        func explorePage(after cursor: String?) async throws(CancellationError) -> DomainResult<StoryPage> {
            let items = (1...8).map { index in
                StorySummary(
                    id: "preview-\(index)",
                    title: "미리보기 스토리 \(index)",
                    oneLineIntro: index.isMultiple(of: 3) ? "" : "한 줄 소개가 두 줄까지 이어지는 미리보기 스토리입니다",
                    genres: index.isMultiple(of: 2) ? ["판타지", "로맨스", "미스터리", "학원"] : [],
                    thumbnailURL: nil,
                    isOriginal: index == 1,
                    turnCount: index,
                    likeCount: 0,
                    authorNickname: nil
                )
            }
            return .success(StoryPage(items: items, nextCursor: nil))
        }
    }

    private struct PreviewAnalytics: AnalyticsTracking {
        func track(_ event: AnalyticsEvent) {}
    }

    #Preview {
        ExploreScreen(
            store: ExploreStore(pages: PreviewExplorePages(), analytics: PreviewAnalytics(), clock: SystemClock()),
            entry: 0,
            onOpenStory: { _ in },
            onOpenSearch: {}
        )
        .manyakTheme()
    }
#endif
