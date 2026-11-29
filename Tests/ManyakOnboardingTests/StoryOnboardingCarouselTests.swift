import CoreGraphics
import ManyakDesignSystem
import Testing

@testable import ManyakOnboarding

@MainActor
@Suite("가입 온보딩 캐러셀")
struct StoryOnboardingCarouselTests {
    private let theme = ManyakTheme.standard

    @Test("카드 폭은 화면 폭의 76%, 360pt, 남은 높이의 3:4 중 가장 작다")
    func cardWidth() {
        let wide = StoryOnboardingCarouselMetrics.make(
            size: CGSize(width: 402, height: 600),
            textAreaHeight: 90,
            sizes: theme.sizes,
            spacing: theme.spacing
        )
        #expect(abs(wide.cardWidth - 402 * 0.76) < 0.001)
        let tablet = StoryOnboardingCarouselMetrics.make(
            size: CGSize(width: 1024, height: 1200),
            textAreaHeight: 90,
            sizes: theme.sizes,
            spacing: theme.spacing
        )
        #expect(tablet.cardWidth == 360)
        let short = StoryOnboardingCarouselMetrics.make(
            size: CGSize(width: 402, height: 500),
            textAreaHeight: 90,
            sizes: theme.sizes,
            spacing: theme.spacing
        )
        // 남은 표지 높이 500 - 24 * 2 - 90 = 362pt의 3:4입니다.
        #expect(abs(short.cardWidth - 271.5) < 0.001)
        // 큰 글자로 남은 높이가 모자라도 화면 폭의 절반 밑으로 줄지 않습니다.
        let tiny = StoryOnboardingCarouselMetrics.make(
            size: CGSize(width: 402, height: 100),
            textAreaHeight: 90,
            sizes: theme.sizes,
            spacing: theme.spacing
        )
        #expect(tiny.cardWidth == 201)
    }

    @Test("낮은 화면의 캐러셀은 420pt이고 큰 글자라 최소 폭 카드가 들어가지 않으면 그만큼 높인다")
    func compactHeight() {
        let normal = StoryOnboardingCarouselMetrics.compactCarouselHeight(
            containerWidth: 402,
            textAreaHeight: 90,
            sizes: theme.sizes,
            spacing: theme.spacing
        )
        #expect(normal == 420)
        let large = StoryOnboardingCarouselMetrics.compactCarouselHeight(
            containerWidth: 402,
            textAreaHeight: 200,
            sizes: theme.sizes,
            spacing: theme.spacing
        )
        #expect(abs(large - (268 + 48 + 200)) < 0.001)
    }

    @Test("두 편 이상이면 첫 스토리가 가운데인 가운데 근처 페이지에서 순환하고 한 편이면 넘기지 않는다")
    func loopPages() {
        #expect(StoryOnboardingCarousel.pageCount(storyCount: 0) == 0)
        #expect(StoryOnboardingCarousel.pageCount(storyCount: 1) == 1)
        #expect(StoryOnboardingCarousel.startPage(storyCount: 1) == 0)
        let start = StoryOnboardingCarousel.startPage(storyCount: 3)
        #expect(start % 3 == 0)
        #expect(abs(start - StoryOnboardingCarousel.loopPageCount / 2) < 3)
    }
}
