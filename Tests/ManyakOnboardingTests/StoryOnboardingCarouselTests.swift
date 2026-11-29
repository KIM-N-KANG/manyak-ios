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
            size: CGSize(width: 402, height: 400),
            textAreaHeight: 90,
            sizes: theme.sizes,
            spacing: theme.spacing
        )
        // 남은 표지 높이 400 - 24 * 2 - 90 = 262pt의 3:4입니다.
        #expect(short.cardWidth == 196.5)
        let tiny = StoryOnboardingCarouselMetrics.make(
            size: CGSize(width: 402, height: 100),
            textAreaHeight: 90,
            sizes: theme.sizes,
            spacing: theme.spacing
        )
        #expect(tiny.cardWidth == 0)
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
