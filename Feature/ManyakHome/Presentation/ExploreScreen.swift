import ManyakAnalytics
import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 탐색 탭 루트입니다. 공개 스토리 표지를 두 열로 붙여 서버가 섞은 순서로 끝까지 넘겨 봅니다.
///
/// 앱이 정한 진입 번호가 바뀔 때만 새로 섞고, 새 순서가 오면 맨 위로 올라갑니다. 받는 동안에는 보던 목록을 둡니다.
/// 상세에서 돌아오거나 테마와 글자 크기를 바꿔도 보던 순서와 위치를 둡니다. 탭 루트 헤더는 앱이 붙입니다.
public struct ExploreScreen: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakToast) private var toast
    @State private var store: ExploreStore
    @State private var position = ScrollPosition(edge: .top)
    private let entry: Int
    private let onOpenStory: (String) -> Void

    /// - Parameters:
    ///   - entry: 탐색 진입 번호입니다. 앱이 다른 탭에서 루트인 탐색 탭으로 들어올 때만 올립니다.
    public init(
        store: ExploreStore,
        entry: Int,
        onOpenStory: @escaping (String) -> Void
    ) {
        _store = State(wrappedValue: store)
        self.entry = entry
        self.onOpenStory = onOpenStory
    }

    public var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(theme.colors.surface)
            .onChange(of: entry, initial: true) { _, new in
                store.send(.entered(new))
            }
            // 새로 섞은 순서가 도착하면 맨 위부터 보입니다. 그 전까지는 보던 목록을 그대로 둡니다. 기다리는 동안 내려 본
            // 위치는 새 순서가 오면 버립니다. 골격으로 바꿔 깜빡이는 것보다 낫다고 봤습니다.
            .onChange(of: store.state.order) { position.scrollTo(edge: .top) }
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
            ManyakContentUnavailableView(HomeText.storiesEmpty)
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
            // 표지 그림이 막대 뒤로 지나가는 목록이라 위쪽은 막대 높이에서 끊기는 hard 모양입니다. 앱 기본 soft는
            // 흐림이 막대 아래 카드까지 번져 화면 위가 뿌옇게 보입니다.
            .scrollEdgeEffectStyle(.hard, for: .top)
            .manyakRefreshable { [store] in await pullToRefresh(store) }
        }
    }
}

/// 탐색 헤더의 검색 버튼입니다. 앱이 헤더 오른쪽에 알림 버튼 바로 왼쪽으로 둡니다.
public struct ExploreSearchButton: View {
    private let action: () -> Void

    public init(action: @escaping () -> Void) {
        self.action = action
    }

    public var body: some View {
        ManyakToolbarButton(.search, accessibilityName: HomeText.searchLabel, action: action)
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
            onOpenStory: { _ in }
        )
        .manyakTheme()
    }
#endif
