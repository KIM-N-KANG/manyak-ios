import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 캐러셀 자리의 크기로 정한 카드 크기입니다.
struct StoryOnboardingCarouselMetrics: Equatable {
    let containerWidth: CGFloat
    let cardWidth: CGFloat
    let spacing: CGFloat

    /// 카드는 화면 폭의 비율과 최대 폭, 남은 높이에 들어가는 3:4 중 가장 작은 쪽입니다.
    /// 남은 높이는 위아래 여백과 글자 크기를 따라 커지는 글 영역을 뺀 표지 높이입니다.
    static func make(
        size: CGSize,
        textAreaHeight: CGFloat,
        sizes: ManyakSizes,
        spacing: ManyakSpacing
    ) -> StoryOnboardingCarouselMetrics {
        let coverHeight = max(0, size.height - spacing.section * 2 - textAreaHeight)
        let width = max(
            0,
            min(size.width * sizes.onboardingCardWidthRatio, sizes.onboardingCardMaxWidth, coverHeight * 3 / 4)
        )
        return StoryOnboardingCarouselMetrics(containerWidth: size.width, cardWidth: width, spacing: spacing.component)
    }
}

/// 캐러셀 자리를 재서 카드 크기를 넘깁니다. 재기 전과 카드가 그려질 수 없는 크기에서는 아무것도 그리지 않습니다.
struct StoryOnboardingCarouselFrame<Content: View>: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var size: CGSize = .zero
    @ViewBuilder let content: (StoryOnboardingCarouselMetrics) -> Content

    var body: some View {
        let metrics = StoryOnboardingCarouselMetrics.make(
            size: size,
            textAreaHeight: textAreaHeight,
            sizes: theme.sizes,
            spacing: theme.spacing
        )
        Color.clear
            .overlay {
                if metrics.cardWidth > 0 { content(metrics) }
            }
            .onGeometryChange(for: CGSize.self, of: \.size) { new in
                size = CGSize(width: new.width.isFinite ? new.width : 0, height: new.height.isFinite ? new.height : 0)
            }
    }

    /// 카드 글 영역의 높이입니다. 제목 한 줄, 소개 두 줄, 위아래 여백, 줄 사이와 테두리 세 개입니다.
    private var textAreaHeight: CGFloat {
        let title = theme.typography.bodyLargeStrong.metrics(for: dynamicTypeSize).lineHeight
        let intro = theme.typography.bodyMedium.metrics(for: dynamicTypeSize).lineHeight
        return title + intro * 2 + theme.spacing.controlHorizontal * 2 + theme.spacing.inline
            + theme.sizes.borderWidth * 3
    }
}

/// 가운데 카드와 양옆 카드 일부가 보이는 순환 캐러셀입니다. 마지막 다음에 첫 스토리로 이어지고 한 편이면 넘기지 않습니다.
///
/// 넘기는 도중 절반을 넘긴 순간 가운데 카드가 바뀝니다. 가운데 카드를 누르면 상세를, 옆 카드를 누르면 그 카드로 넘깁니다.
struct StoryOnboardingCarousel: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 가운데 페이지입니다. 회전과 테마 변경 뒤에도 같은 카드가 가운데에 남습니다.
    @State private var position: Int?

    let stories: [StorySummary]
    let metrics: StoryOnboardingCarouselMetrics
    let isLocked: Bool
    let onSelect: (Int) -> Void
    let onOpen: (Int, StoryOnboardingDetailSource) -> Void

    /// 순환용 가상 페이지 수입니다. 한쪽으로 이만큼 넘기면 끝에 닿지만 실제로 닿을 일은 없습니다.
    static let loopPageCount = 10_000

    static func pageCount(storyCount: Int) -> Int {
        storyCount >= 2 ? loopPageCount : storyCount
    }

    /// 첫 스토리가 가운데에 오는 가운데 근처 페이지입니다.
    static func startPage(storyCount: Int) -> Int {
        guard storyCount >= 2 else { return 0 }
        let middle = loopPageCount / 2
        return middle - middle % storyCount
    }

    var body: some View {
        let count = stories.count
        let current = position ?? Self.startPage(storyCount: count)
        let sideScale = theme.sizes.onboardingSideCardScale
        let sideOpacity = theme.sizes.onboardingSideCardOpacity
        let pitch = metrics.cardWidth + metrics.spacing
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .center, spacing: metrics.spacing) {
                ForEach(0..<Self.pageCount(storyCount: count), id: \.self) { page in
                    let index = page % count
                    StoryOnboardingCard(
                        story: stories[index],
                        isCenter: page == current,
                        onOpen: { onOpen(index, $0) },
                        onSelectSide: { move(to: page) }
                    )
                    .frame(width: metrics.cardWidth)
                    .visualEffect { content, proxy in
                        // 가운데에서 한 칸 떨어질 때까지 줄고 흐려집니다. 가운데 쪽 변을 기준으로 줄여 카드 사이가 그대로입니다.
                        let scroll = proxy.bounds(of: .scrollView) ?? .zero
                        let offset = (proxy.size.width / 2 - scroll.midX) / max(pitch, 1)
                        let distance = min(abs(offset), 1)
                        return
                            content
                            .scaleEffect(1 - (1 - sideScale) * distance, anchor: offset > 0 ? .leading : .trailing)
                            .opacity(1 - (1 - sideOpacity) * distance)
                    }
                }
            }
            .scrollTargetLayout()
            .padding(.vertical, theme.spacing.section)
        }
        .contentMargins(.horizontal, max(0, (metrics.containerWidth - metrics.cardWidth) / 2), for: .scrollContent)
        .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
        .scrollPosition(id: $position, anchor: .center)
        // 카드 그림자와 옆 카드가 스크롤 뷰 경계에서 잘리지 않게 합니다.
        .scrollClipDisabled()
        .scrollDisabled(count < 2 || isLocked)
        .onAppear {
            if position == nil { position = Self.startPage(storyCount: count) }
            onSelect(current % max(count, 1))
        }
        .onChange(of: position) { _, page in
            if let page { onSelect(page % max(count, 1)) }
        }
    }

    private func move(to page: Int) {
        guard !isLocked else { return }
        if reduceMotion {
            position = page
        } else {
            withAnimation(.easeInOut(duration: Double(theme.motion.elementEnterMillis) / 1000)) { position = page }
        }
    }
}

/// 캐러셀 카드입니다. 위 표지, 구분선 아래 한 줄 제목과 "상세 보기", 두 줄 자리의 소개입니다.
///
/// 표지 위에는 아무것도 얹지 않습니다. 옆 카드의 "상세 보기"는 글자만 그리고 누르면 그 카드로 넘깁니다.
private struct StoryOnboardingCard: View {
    @Environment(\.manyakTheme) private var theme

    let story: StorySummary
    let isCenter: Bool
    let onOpen: (StoryOnboardingDetailSource) -> Void
    let onSelectSide: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            cover
            theme.colors.border.frame(height: theme.sizes.borderWidth)
            VStack(alignment: .leading, spacing: theme.spacing.inline) {
                HStack(spacing: theme.spacing.compact) {
                    Text(story.title)
                        .manyakTextStyle(theme.typography.bodyLargeStrong)
                        .foregroundStyle(theme.colors.text)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if isCenter {
                        Button {
                            onOpen(.button)
                        } label: {
                            detailLabel.contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    } else {
                        detailLabel
                    }
                }
                ZStack(alignment: .topLeading) {
                    Text(verbatim: "\n").hidden()
                    Text(story.oneLineIntro).lineLimit(2)
                }
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.textSubtle)
            }
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.vertical, theme.spacing.controlHorizontal)
        }
        .background(theme.colors.surfaceRaised)
        .clipShape(theme.shapes.featureCard)
        .overlay {
            theme.shapes.featureCard.strokeBorder(theme.colors.border, lineWidth: theme.sizes.borderWidth)
        }
        .contentShape(theme.shapes.featureCard)
        // 안쪽 "상세 보기" 버튼이 먼저 눌리고 나머지 자리는 카드 누름입니다.
        .onTapGesture { activate() }
        .shadow(
            color: theme.colors.featureCardShadow,
            radius: theme.sizes.featureCardShadowRadius,
            y: theme.sizes.featureCardShadowOffset
        )
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(story.oneLineIntro.isEmpty ? story.title : "\(story.title), \(story.oneLineIntro)")
        .accessibilityHint(isCenter ? StoryOnboardingText.detail : StoryOnboardingText.selectStory)
        .accessibilityAddTraits(isCenter ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { activate() }
    }

    private func activate() {
        if isCenter { onOpen(.card) } else { onSelectSide() }
    }

    private var cover: some View {
        Color.clear
            .aspectRatio(3 / 4, contentMode: .fit)
            .overlay {
                if let url = story.thumbnailURL.flatMap(URL.init(string:)) {
                    ManyakRemoteImage(url: url)
                        .background(theme.colors.backgroundNeutral)
                } else {
                    ManyakStoryCoverPlaceholder()
                }
            }
            .clipped()
    }

    private var detailLabel: some View {
        HStack(spacing: theme.spacing.hairline) {
            Text(StoryOnboardingText.detail)
                .manyakTextStyle(theme.typography.labelSmall)
            Image(ManyakIcon.chevronRight)
                .resizable()
                .frame(width: theme.sizes.iconTiny, height: theme.sizes.iconTiny)
        }
        .foregroundStyle(theme.colors.textSubtlest)
    }
}

/// 첫 조회의 골격입니다. 실제 캐러셀과 같은 크기로 가운데 카드와 양옆 카드 일부를 그립니다.
struct StoryOnboardingSkeleton: View {
    @Environment(\.manyakTheme) private var theme

    let metrics: StoryOnboardingCarouselMetrics

    var body: some View {
        let pitch = metrics.cardWidth + metrics.spacing
        let scale = theme.sizes.onboardingSideCardScale
        let opacity = theme.sizes.onboardingSideCardOpacity
        ManyakSkeleton {
            // 옆 카드는 자리만 옮겨 그려 넘치는 줄이 배치 크기에 들어가지 않습니다.
            ZStack {
                card.scaleEffect(scale, anchor: .trailing).opacity(opacity).offset(x: -pitch)
                card
                card.scaleEffect(scale, anchor: .leading).opacity(opacity).offset(x: pitch)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(StoryOnboardingText.loading)
    }

    private var card: some View {
        ManyakSkeletonBlock(shape: theme.shapes.featureCard)
            .frame(width: metrics.cardWidth)
            .padding(.vertical, theme.spacing.section)
    }
}
