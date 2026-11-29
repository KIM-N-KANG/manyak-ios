import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 탐색과 검색 결과가 함께 쓰는 두 열 타일 그리드입니다. 화면 좌우 끝까지 채우고 칸 사이는 2pt입니다.
///
/// 칸은 순번으로 자리를 지킵니다. 새로 섞어도 칸이 그대로 남아 칸 안에서 타일만 바뀝니다. 다음 페이지를 받는 동안
/// 목록 끝에 골격 칸을, 실패하면 다시 시도를 둡니다.
struct StoryTileGrid: View {
    @Environment(\.manyakTheme) private var theme

    let stories: [StorySummary]
    let trailingSkeletonCount: Int
    let loadMoreFailed: Bool
    let onItemAppeared: (Int) -> Void
    let onImpressed: (Int) -> Void
    let onTap: (Int) -> Void
    let onRetryMore: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            LazyVGrid(columns: Self.columns(theme), spacing: theme.spacing.hairline) {
                ForEach(Array(stories.enumerated()), id: \.offset) { index, story in
                    StoryTile(story: story, position: index) { onTap(index) }
                        .onAppear { onItemAppeared(index) }
                        .modifier(ImpressionTracker { onImpressed(index) })
                }
                ForEach(0..<trailingSkeletonCount, id: \.self) { index in
                    StoryTileSkeleton()
                        .manyakSkeletonPulse()
                        .modifier(LoadingAnnouncement(isAnnounced: index == 0))
                }
            }
            if loadMoreFailed {
                ManyakLoadMoreRetry(onRetry: onRetryMore)
            }
        }
    }

    static func columns(_ theme: ManyakTheme) -> [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: theme.spacing.hairline), count: 2)
    }
}

/// 첫 조회의 골격입니다. 실제 타일과 같은 높이의 칸 12장이 함께 맥동합니다.
struct StoryTileGridSkeleton: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        ScrollView {
            LazyVGrid(columns: StoryTileGrid.columns(theme), spacing: theme.spacing.hairline) {
                ForEach(0..<12, id: \.self) { _ in
                    StoryTileSkeleton()
                }
            }
        }
        .scrollDisabled(true)
        .manyakSkeletonPulse()
        .manyakAppearsAfterDelay()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HomeText.loading)
    }
}

/// 다음 페이지 골격의 첫 칸만 "스토리 불러오는 중"으로 읽고 나머지는 탐색 대상에서 뺍니다.
private struct LoadingAnnouncement: ViewModifier {
    let isAnnounced: Bool

    func body(content: Content) -> some View {
        if isAnnounced {
            content
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(HomeText.loading)
                .accessibilityHidden(false)
        } else {
            content.accessibilityHidden(true)
        }
    }
}

/// 칸이 절반 넘게 1초 동안 보이면 노출로 셉니다. 중복은 Store가 거릅니다.
private struct ImpressionTracker: ViewModifier {
    let onImpressed: () -> Void

    @State private var isVisible = false

    func body(content: Content) -> some View {
        content
            .onScrollVisibilityChange(threshold: 0.5) { isVisible = $0 }
            .task(id: isVisible) {
                guard isVisible else { return }
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                onImpressed()
            }
    }
}
