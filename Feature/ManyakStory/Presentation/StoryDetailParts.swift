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
                                .manyakImageViewerSource(url)
                        }
                        .buttonStyle(.plain)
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
struct StoryDetailMeta: View {
    @Environment(\.manyakTheme) private var theme

    let detail: StoryDetail

    var body: some View {
        let rows = self.rows
        if !rows.isEmpty {
            VStack(spacing: theme.spacing.gutter) {
                ForEach(rows, id: \.label) { row in
                    HStack(alignment: .firstTextBaseline, spacing: theme.spacing.gutter) {
                        Text(row.label)
                            .manyakTextStyle(theme.typography.labelLarge)
                        Spacer(minLength: 0)
                        Text(row.value)
                            .manyakTextStyle(theme.typography.bodyMedium)
                            .multilineTextAlignment(.trailing)
                    }
                    .foregroundStyle(theme.colors.textSubtle)
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(theme.spacing.gutter)
            .frame(maxWidth: .infinity)
            .background(theme.colors.backgroundNeutral)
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

/// 첫 조회의 골격입니다. 본문과 같은 순서로 표지, 제목, 소개, 장르와 구획 하나를 둡니다.
struct StoryDetailSkeleton: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        ManyakSkeleton {
            VStack(alignment: .leading, spacing: theme.spacing.block) {
                ManyakSkeletonBlock(shape: Rectangle())
                    .aspectRatio(3 / 4, contentMode: .fit)
                VStack(alignment: .leading, spacing: theme.spacing.compact) {
                    bar(widthRatio: 0.6, height: theme.sizes.skeletonTitleBar)
                    bar(widthRatio: 0.9, height: theme.sizes.skeletonLineBar)
                    HStack(spacing: theme.spacing.inline) {
                        ForEach(0..<3, id: \.self) { _ in
                            ManyakSkeletonBlock()
                                .frame(width: theme.sizes.skeletonGenreBarWidth, height: theme.sizes.storyBadgeLarge)
                        }
                    }
                }
                .padding(.horizontal, theme.spacing.gutter)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea(edges: .top)
    }

    private func bar(widthRatio: CGFloat, height: CGFloat) -> some View {
        GeometryReader { proxy in
            ManyakSkeletonBlock().frame(width: proxy.size.width * widthRatio, height: height)
        }
        .frame(height: height)
    }
}
