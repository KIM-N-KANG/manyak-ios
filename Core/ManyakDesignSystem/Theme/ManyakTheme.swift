import CoreText
import SwiftUI

/// 화면이 디자인 값을 읽는 유일한 통로입니다. `@Environment(\.manyakTheme)`로 읽습니다.
///
/// 테마를 읽는 뷰는 이 값을 하나씩 들고 있으므로 참조 하나 크기의 클래스로 둡니다. 여섯 묶음을 값으로 담은 구조체는
/// 2KB가 넘어, 그런 하위 뷰가 많은 목록에서 실기기의 메인 스레드 스택이 넘칩니다.
public final class ManyakTheme: Sendable {
    public let colors: ManyakColors
    public let typography: ManyakTypography
    public let spacing: ManyakSpacing
    public let shapes: ManyakShapes
    public let sizes: ManyakSizes
    public let motion: ManyakMotion

    public static let standard = ManyakTheme()

    private init() {
        colors = .standard
        typography = .standard
        spacing = .standard
        shapes = .standard
        sizes = .standard
        motion = .standard
    }
}

extension EnvironmentValues {
    @Entry public var manyakTheme: ManyakTheme = .standard
}

extension View {
    /// 앱 루트에 한 번 둡니다. SwiftUI 기본 강조색, 글꼴과 글자 색이 앱 내용에 나타나지 않게 합니다.
    ///
    /// 강조색은 글자색입니다. 시스템 부품(막대 글자 버튼, 탭 선택, 메뉴 아이콘)이 브랜드 초록으로 칠해지지 않고,
    /// 브랜드 색은 주 동작 버튼처럼 쓰는 쪽이 직접 칠한 곳과 알림창 기본 버튼에만 나타납니다.
    public func manyakTheme() -> some View {
        ManyakFonts.register()
        ManyakAlertTint.applyOnce()
        let theme = ManyakTheme.standard
        return
            self
            .manyakTextStyle(theme.typography.bodyMedium)
            .foregroundStyle(theme.colors.text)
            .tint(theme.colors.text)
            .environment(\.manyakTheme, theme)
    }
}

/// 시스템 알림창의 기본 버튼 바탕색입니다.
///
/// 알림창 기본 버튼의 바탕은 SwiftUI tint가 아니라 알림창 뷰의 UIKit tintColor를 따르고, 그 값은 창의 강조색(AccentColor)을
/// 물려받습니다. 강조색은 앱 전체에서 글자색이라 알림창 안에서만 brand로 바꿉니다. 글자는 시스템 값이라 기본 버튼은 흰 글자,
/// 취소는 시스템 글자 색이고 파괴 역할은 빨간 글자 그대로입니다.
@MainActor
enum ManyakAlertTint {
    private static var isApplied = false

    /// appearance는 프로세스 전역 설정이라 뷰 본문이 다시 그려질 때마다 쓰지 않고 처음 한 번만 씁니다.
    /// brand는 동적 색이라 한 번 둔 값이 라이트와 다크 전환을 따릅니다.
    static func applyOnce() {
        guard !isApplied else { return }
        isApplied = true
        UIView.appearance(whenContainedInInstancesOf: [UIAlertController.self]).tintColor =
            UIColor(ManyakTheme.standard.colors.brand)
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
