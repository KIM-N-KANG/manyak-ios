import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 홈 섹션의 카드 한 장입니다. 표지 아래 제목, 두 줄 자리의 소개와 장르 뱃지 한 줄을 둡니다.
///
/// 표지 위에는 왼쪽 위 ORIGINAL 태그와 오른쪽 아래 턴 수 뱃지만 둡니다. 작성자와 좋아요 수는 상세에서 보입니다.
struct HomeStoryCard: View {
    @Environment(\.manyakTheme) private var theme

    let story: StorySummary
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: theme.spacing.compact) {
                cover
                VStack(alignment: .leading, spacing: 0) {
                    Text(story.title)
                        .manyakTextStyle(theme.typography.bodyLargeStrong)
                        .foregroundStyle(theme.colors.text)
                        .lineLimit(1)
                    // 소개가 짧거나 비어도 두 줄 자리를 지켜 같은 줄의 카드 높이가 같습니다.
                    ZStack(alignment: .topLeading) {
                        Text(verbatim: "\n").hidden()
                        Text(Self.characterWrapped(story.oneLineIntro)).lineLimit(2)
                    }
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textSubtle)
                    .padding(.top, theme.spacing.hairline)
                    if !story.genres.isEmpty {
                        ManyakGenreBadgeRow(story.genres, scale: .compact)
                            .padding(.top, theme.spacing.compact)
                    }
                }
                .padding(.horizontal, theme.spacing.inline)
            }
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .contentShape(.rect)
        }
        .buttonStyle(.manyakPressable(Rectangle()))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.accessibilityLabel(story))
        .accessibilityAddTraits(.isButton)
    }

    /// 표지만 보이는 탐색 칸과 달리 카드 아래 글이 보이므로 소개, 장르와 턴 수까지 읽습니다.
    static func accessibilityLabel(_ story: StorySummary) -> String {
        var parts = [StoryTile.accessibilityLabel(story)]
        if !story.oneLineIntro.isEmpty { parts.append(story.oneLineIntro) }
        if !story.genres.isEmpty { parts.append(story.genres.joined(separator: ", ")) }
        parts.append(ManyakCoverCountBadge.accessibilityLabel(.turns, count: story.turnCount))
        return parts.joined(separator: ", ")
    }

    /// 한글 글자 사이에 폭 없는 공백을 넣어 줄 끝을 글자 단위로 채웁니다. 기본 줄바꿈은 한글을 어절 단위로 끊어
    /// 좁은 카드에서 말줄임 앞에 빈자리가 크게 남습니다. 영문 단어는 그대로 둡니다.
    static func characterWrapped(_ text: String) -> String {
        var result = ""
        var previousIsHangul = false
        for character in text {
            let isHangul = character.unicodeScalars.first.map(Self.isHangul) ?? false
            if !result.isEmpty, isHangul || previousIsHangul { result.append("\u{200B}") }
            result.append(character)
            previousIsHangul = isHangul
        }
        return result
    }

    private static func isHangul(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0xAC00...0xD7A3, 0x1100...0x11FF, 0x3130...0x318F: true
        default: false
        }
    }

    /// 바깥을 border 색으로 칠하고 표지를 1pt 안으로 들여 선과 표지가 같은 픽셀에서 겹치지 않게 합니다.
    private var cover: some View {
        let outer = theme.shapes.card
        let inner = RoundedRectangle(cornerRadius: outer.cornerSize.width - theme.sizes.borderWidth)
        return Color.clear
            .aspectRatio(3 / 4, contentMode: .fit)
            .overlay {
                Group {
                    if let url = story.coverURL {
                        ManyakRemoteImage(url: url)
                            .background(theme.colors.backgroundNeutral)
                    } else {
                        ManyakStoryCoverPlaceholder()
                    }
                }
                // 태그 바탕의 왼쪽 위가 표지 곡률을 따르도록 표지와 함께 자릅니다.
                .overlay(alignment: .topLeading) {
                    if story.isOriginal {
                        ManyakOriginalTag()
                            .frame(width: theme.sizes.homeOriginalTagWidth)
                    }
                }
                .clipShape(inner)
                .padding(theme.sizes.borderWidth)
            }
            .overlay(alignment: .bottomTrailing) {
                ManyakCoverCountBadge(.turns, count: story.turnCount, scale: .compact)
                    .padding(theme.spacing.compact)
            }
            .background(theme.colors.border, in: outer)
            .accessibilityHidden(true)
    }
}

/// 첫 조회의 골격입니다. 섹션 두 개에 실제 줄과 같은 배치의 카드 세 장을 둡니다. 글은 자리 표시 값으로 그려
/// 글자 크기가 바뀌어도 불러온 뒤 같은 자리에 놓입니다.
struct HomeSkeleton: View {
    @Environment(\.manyakTheme) private var theme

    let cardWidth: CGFloat

    var body: some View {
        ManyakSkeleton {
            VStack(alignment: .leading, spacing: theme.spacing.block) {
                ForEach(0..<2, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: theme.spacing.component) {
                        Text(verbatim: "섹션 이름 자리")
                            .manyakTextStyle(theme.typography.titleLarge)
                            .lineLimit(1)
                            .padding(.horizontal, theme.spacing.gutter)
                        // 실제 줄처럼 두 장과 셋째 카드의 앞 8pt만 보입니다. 넘치는 줄은 가로 스크롤 안에 둡니다.
                        ScrollView(.horizontal) {
                            HStack(alignment: .top, spacing: theme.spacing.compact) {
                                ForEach(0..<3, id: \.self) { _ in
                                    card
                                }
                            }
                            .padding(.horizontal, theme.spacing.gutter)
                        }
                        .scrollIndicators(.hidden)
                    }
                }
            }
            .manyakSkeletonPlaceholder()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HomeText.loading)
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            ManyakSkeletonBlock(shape: theme.shapes.card)
                .aspectRatio(3 / 4, contentMode: .fit)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: "스토리 제목")
                    .manyakTextStyle(theme.typography.bodyLargeStrong)
                    .lineLimit(1)
                Text(verbatim: "한 줄 소개의 첫 줄 자리\n둘째 줄 자리")
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .lineLimit(2)
                    .padding(.top, theme.spacing.hairline)
                ManyakGenreBadge("장르", scale: .compact)
                    .manyakSkeletonShape(theme.shapes.pill)
                    .padding(.top, theme.spacing.compact)
            }
            .padding(.horizontal, theme.spacing.inline)
        }
        .frame(width: cardWidth)
    }
}
