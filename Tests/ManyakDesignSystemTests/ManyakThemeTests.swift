import ManyakDesignSystem
import SwiftUI
import Testing
import UIKit

@Suite("디자인 토큰")
struct ManyakThemeTests {
    private let theme = ManyakTheme.standard

    private var allStyles: [ManyakTextStyle] {
        let typography = theme.typography
        return [
            typography.labelTiny, typography.labelSmall, typography.labelLarge, typography.bodySmall,
            typography.bodyMedium, typography.bodyMediumStrong, typography.bodyLarge, typography.bodyLargeStrong,
            typography.bodyReading, typography.bodyReadingSmall, typography.titleMedium,
            typography.titleMediumStrong, typography.titleLarge, typography.headlineSmall,
        ]
    }

    @Test("번들 글꼴을 등록하면 다섯 굵기를 PostScript 이름으로 찾는다")
    func registersBundledFonts() {
        ManyakFonts.register()
        ManyakFonts.register()

        for face in ManyakFontFace.allCases {
            #expect(UIFont(name: face.rawValue, size: 14)?.fontName == face.rawValue)
        }
    }

    @Test("기본 글자 크기에서는 토큰의 크기와 행간을 그대로 쓴다")
    func usesTokenValuesAtDefaultSize() {
        for style in allStyles {
            let metrics = style.metrics(for: .large)

            #expect(metrics.size == style.size)
            #expect(metrics.lineHeight == style.lineHeight)
        }
    }

    @Test("글자 크기 설정을 따라 커지고 행간과 자간은 크기에 대한 비율을 유지한다")
    func scalesWithDynamicTypeKeepingRatios() {
        for style in allStyles {
            var previous: CGFloat = 0
            for dynamicTypeSize in DynamicTypeSize.allCases {
                let metrics = style.metrics(for: dynamicTypeSize)

                #expect(metrics.size >= previous)
                #expect(abs(metrics.lineHeight / metrics.size - style.lineHeight / style.size) < 0.0001)
                #expect(abs(metrics.tracking - metrics.size * style.letterSpacing) < 0.0001)
                previous = metrics.size
            }
            #expect(style.metrics(for: .accessibility5).size > style.size * 2)
        }
    }

    @Test("아이콘 길이는 기본 글자 크기에서 그대로이고 큰 글자에서는 옆 글자와 같은 비율로 커진다")
    func scalesLengthLikeText() {
        let sizes = theme.sizes
        for style in allStyles {
            #expect(style.scaled(sizes.icon, for: .large) == sizes.icon)
            for size in [DynamicTypeSize.xxxLarge, .accessibility5] {
                let textRatio = style.metrics(for: size).size / style.size
                #expect(abs(style.scaled(sizes.icon, for: size) / sizes.icon - textRatio) < 0.05)
                #expect(style.scaled(sizes.icon, for: size) > sizes.icon)
            }
            #expect(style.scaled(sizes.icon, for: .xSmall) <= sizes.icon)
        }
    }

    @Test("대문자 높이는 글자 크기보다 작고 글자 크기 설정을 따라 같은 비율로 커진다")
    func capHeightScalesWithText() {
        ManyakFonts.register()

        for style in allStyles {
            let ratio = style.capHeight(for: .large) / style.size
            #expect(ratio > 0.5 && ratio < 0.85)
            for size in [DynamicTypeSize.xSmall, .xxxLarge, .accessibility5] {
                let scaledRatio = style.capHeight(for: size) / style.metrics(for: size).size
                #expect(abs(scaledRatio - ratio) < 0.001)
            }
            #expect(style.capHeight(for: .accessibility5) > style.capHeight(for: .large))
        }
    }

    @Test("읽는 본문 두 역할만 MaruBuri와 -2% 자간을 쓴다")
    func readingStylesUseMaruBuri() {
        let reading = [theme.typography.bodyReading, theme.typography.bodyReadingSmall]

        for style in allStyles {
            let isReading = reading.contains(style)
            #expect([.maruBuriRegular, .maruBuriBold].contains(style.face) == isReading)
            #expect(style.letterSpacing == (isReading ? -0.02 : 0))
        }
    }

    @Test("색은 놓인 자리의 라이트와 다크 모양에 따라 다른 값으로 그려진다")
    func resolvesLightAndDarkColors() {
        var light = EnvironmentValues()
        light.colorScheme = .light
        var dark = EnvironmentValues()
        dark.colorScheme = .dark

        #expect(theme.colors.text.resolve(in: light).description == "#131313FF")
        #expect(theme.colors.text.resolve(in: dark).description == "#FCFCFCFF")
        #expect(theme.colors.surface.resolve(in: light).description == "#FCFCFCFF")
        #expect(theme.colors.surface.resolve(in: dark).description == "#131313FF")
        #expect(theme.colors.brand.resolve(in: light) == theme.colors.brand.resolve(in: dark))
    }

    @Test("테마 값은 참조 하나 크기라 테마를 읽는 뷰마다 토큰 묶음을 통째로 들지 않는다")
    func themeValueIsOneReference() {
        #expect(MemoryLayout<ManyakTheme>.size <= MemoryLayout<AnyObject>.size)
    }

    @Test("작은 조작의 보이는 크기와 관계없이 최소 터치 영역은 44pt다")
    func minimumTouchTargetIsAppleRecommendation() {
        #expect(theme.sizes.minimumTouchTarget == 44)
        #expect(theme.sizes.controlTiny < theme.sizes.minimumTouchTarget)
    }
}
