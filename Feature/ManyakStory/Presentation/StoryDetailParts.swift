import ManyakDesignSystem
import SwiftUI

/// 화면 폭 전체의 각진 3:4 표지와 아래 구분선입니다. 오른쪽 아래에 좋아요 수와 턴 수를 둡니다.
struct StoryDetailHero: View {
    @Environment(\.manyakTheme) private var theme

    let detail: StoryDetail
    let coverFailed: Bool
    let onFailure: () -> Void
    let onOpen: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Color.clear
                .aspectRatio(3 / 4, contentMode: .fit)
                .overlay {
                    if let url = detail.coverURL, !coverFailed {
                        Button(action: onOpen) {
                            ManyakRemoteImage(url: url, onFailure: onFailure)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .clipped()
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .manyakImageViewerSource()
                        .accessibilityLabel(StoryDetailText.thumbnailOpen)
                    } else {
                        ManyakStoryCoverPlaceholder()
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    HStack(spacing: theme.spacing.inline) {
                        ManyakCoverCountBadge(.likes, count: detail.likeCount, scale: .large)
                        ManyakCoverCountBadge(.turns, count: detail.turnCount, scale: .large)
                    }
                    .padding(theme.spacing.component)
                }
                .clipped()
            theme.colors.border
                .frame(height: theme.sizes.borderWidth)
        }
    }
}

/// 제작자, 생성일과 소유자에게만 보이는 공개 범위입니다. 하나도 없으면 그리지 않습니다.
/// 구획 제목과 좌우 여백은 화면이 둡니다. 하단 버튼이 바탕 없이 본문 위에 뜨므로 띠 바탕을 깔지 않습니다.
struct StoryDetailMeta: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let detail: StoryDetail

    var body: some View {
        // 접근성 글자 크기에서는 이름과 값이 한 줄에 들지 않아 위아래로 둡니다.
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let rowLayout =
            isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: theme.spacing.inline))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: theme.spacing.gutter))
        VStack(alignment: .leading, spacing: theme.spacing.component) {
            ForEach(rows, id: \.label) { row in
                rowLayout {
                    Text(row.label)
                        .foregroundStyle(theme.colors.textSubtle)
                        .layoutPriority(1)
                    Text(row.value)
                        .foregroundStyle(theme.colors.text)
                        .multilineTextAlignment(isStacked ? .leading : .trailing)
                        .frame(maxWidth: .infinity, alignment: isStacked ? .leading : .trailing)
                }
                .manyakTextStyle(theme.typography.bodyLarge)
                .accessibilityElement(children: .combine)
            }
        }
    }

    static func hasRows(_ detail: StoryDetail) -> Bool {
        detail.authorNickname != nil || detail.createdDate != nil || (detail.isOwner && detail.visibility != nil)
    }

    private var rows: [(label: String, value: String)] {
        var rows: [(label: String, value: String)] = []
        if let author = detail.authorNickname { rows.append((StoryDetailText.author, author)) }
        if let date = detail.createdDate { rows.append((StoryDetailText.createdAt, date)) }
        if detail.isOwner, let visibility = detail.visibility {
            rows.append(
                (
                    StoryDetailText.visibility,
                    visibility == .public ? StoryDetailText.visibilityPublic : StoryDetailText.visibilityPrivate
                )
            )
        }
        return rows
    }
}

/// 첫 조회의 골격입니다. 본문과 같은 배치로 표지, 아래 선, 제목, 한 줄 소개와 장르 뱃지 자리를 둡니다.
/// 글은 자리 표시 값으로 그려 불러온 뒤 같은 자리에 놓입니다.
struct StoryDetailSkeleton: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        ManyakSkeleton {
            VStack(alignment: .leading, spacing: 0) {
                // 본문은 스크롤 안이라 표지가 늘 화면 폭입니다. 골격은 스크롤 밖이라 큰 글자에서 글이 높이를 차지해도
                // 표지가 줄지 않게 폭 기준 높이로 고정합니다.
                ManyakSkeletonBlock(shape: Rectangle())
                    .aspectRatio(3 / 4, contentMode: .fit)
                    .fixedSize(horizontal: false, vertical: true)
                // 표지 아래 선 자리입니다. 표지 골격과 이어 칠합니다.
                ManyakSkeletonBlock(shape: Rectangle())
                    .frame(height: theme.sizes.borderWidth)
                VStack(alignment: .leading, spacing: theme.spacing.component) {
                    VStack(alignment: .leading, spacing: theme.spacing.compact) {
                        Text(verbatim: "스토리 제목 자리")
                            .manyakTextStyle(theme.typography.headlineSmall)
                        Text(verbatim: "한 줄 소개가 들어가는 자리입니다")
                            .manyakTextStyle(theme.typography.bodyLarge)
                    }
                    HStack(spacing: theme.spacing.inline) {
                        ForEach(0..<2, id: \.self) { _ in
                            ManyakGenreBadge("장르", scale: .large)
                                .manyakSkeletonShape(theme.shapes.pill)
                        }
                    }
                }
                .padding(.horizontal, theme.spacing.gutter)
                .padding(.top, theme.spacing.gutter)
                .manyakSkeletonPlaceholder()
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea(edges: .top)
    }
}
