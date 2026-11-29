import CoreText
import SwiftUI

/// 화면이 디자인 값을 읽는 유일한 통로입니다. `@Environment(\.manyakTheme)`로 읽습니다.
public struct ManyakTheme: Sendable {
    public let colors: ManyakColors
    public let typography: ManyakTypography
    public let spacing: ManyakSpacing
    public let shapes: ManyakShapes
    public let sizes: ManyakSizes
    public let motion: ManyakMotion

    public static let standard = ManyakTheme(
        colors: .standard,
        typography: .standard,
        spacing: .standard,
        shapes: .standard,
        sizes: .standard,
        motion: .standard
    )
}

extension EnvironmentValues {
    @Entry public var manyakTheme: ManyakTheme = .standard
}

extension View {
    /// 앱 루트에 한 번 둡니다. SwiftUI 기본 강조색, 글꼴과 글자 색이 앱 내용에 나타나지 않게 합니다.
    public func manyakTheme() -> some View {
        ManyakFonts.register()
        let theme = ManyakTheme.standard
        return
            self
            .manyakTextStyle(theme.typography.bodyMedium)
            .foregroundStyle(theme.colors.text)
            .tint(theme.colors.textBrand)
            .environment(\.manyakTheme, theme)
    }
}

/// 번들 글꼴 등록입니다.
public enum ManyakFonts {
    /// `manyakTheme()`이 그리기 전에 부릅니다. 이미 등록한 글꼴은 다시 등록하지 않습니다.
    public static func register() {
        for face in ManyakFontFace.allCases where UIFont(name: face.rawValue, size: 12) == nil {
            guard let url = Bundle.module.url(forResource: face.fileName, withExtension: nil) else {
                assertionFailure("글꼴 파일이 번들에 없습니다: \(face.fileName)")
                continue
            }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}
