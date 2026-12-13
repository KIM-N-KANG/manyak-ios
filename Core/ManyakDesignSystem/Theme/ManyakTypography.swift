import SwiftUI
import UIKit

/// 번들 글꼴의 PostScript 이름입니다. 굵기는 400, 500, 700만 둡니다.
public enum ManyakFontFace: String, CaseIterable, Sendable {
    case pretendardRegular = "Pretendard-Regular"
    case pretendardMedium = "Pretendard-Medium"
    case pretendardBold = "Pretendard-Bold"
    case maruBuriRegular = "MaruBuriot-Regular"
    case maruBuriBold = "MaruBuriot-Bold"

    var fileName: String {
        switch self {
        case .pretendardRegular: "pretendard_regular.ttf"
        case .pretendardMedium: "pretendard_medium.ttf"
        case .pretendardBold: "pretendard_bold.ttf"
        // 배포된 TTF의 TrueType 힌팅이 작은 크기에서 획 굵기를 들쭉날쭉하게 만들어 OTF를 씁니다.
        case .maruBuriRegular: "maru_buri_regular.otf"
        case .maruBuriBold: "maru_buri_bold.otf"
        }
    }
}

/// 글자 역할 하나의 글꼴, 크기, 행간과 자간입니다. 크기와 행간은 Dynamic Type 기본 크기에서의 값입니다.
public struct ManyakTextStyle: Sendable, Equatable {
    public let face: ManyakFontFace
    public let size: CGFloat
    public let lineHeight: CGFloat
    /// 현재 크기에 대한 비율. -0.02는 크기의 -2%입니다.
    public let letterSpacing: CGFloat
    /// Dynamic Type으로 키울 때 따르는 시스템 텍스트 스타일
    public let relativeTo: Font.TextStyle

    init(
        _ face: ManyakFontFace,
        size: CGFloat,
        lineHeight: CGFloat,
        letterSpacing: CGFloat = 0,
        relativeTo: Font.TextStyle
    ) {
        self.face = face
        self.size = size
        self.lineHeight = lineHeight
        self.letterSpacing = letterSpacing
        self.relativeTo = relativeTo
    }

    /// 행간과 자간 없이 글꼴만 바꾸면 위에서 내려온 행간이 남으므로 `manyakTextStyle(_:)`로만 적용합니다.
    var font: Font {
        .custom(face.rawValue, size: size, relativeTo: relativeTo)
    }

    /// 글자 크기 설정에 맞춰 키운 크기와 행간, 자간입니다. 행간과 자간은 크기에 대한 비율을 유지합니다.
    public func metrics(for dynamicTypeSize: DynamicTypeSize) -> Metrics {
        let scaled = scaled(size, for: dynamicTypeSize)
        return Metrics(
            size: scaled,
            lineHeight: scaled * lineHeight / size,
            tracking: scaled * letterSpacing
        )
    }

    /// 글자 크기 설정에 맞춰 키운 글꼴의 대문자 높이입니다. 글자 옆에 둔 점이나 배지를 첫 줄 글자 높이의 가운데에 맞출 때 씁니다.
    public func capHeight(for dynamicTypeSize: DynamicTypeSize) -> CGFloat {
        let size = metrics(for: dynamicTypeSize).size
        return UIFont(name: face.rawValue, size: size)?.capHeight ?? size * 0.7
    }

    /// 기본 글자 크기에서 `value`인 길이를 이 글자 역할과 같은 비율로 키운 값입니다.
    /// 아이콘처럼 글자 옆에 놓여 글자와 함께 커져야 하는 길이에 씁니다.
    public func scaled(_ value: CGFloat, for dynamicTypeSize: DynamicTypeSize) -> CGFloat {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(dynamicTypeSize))
        return UIFontMetrics(forTextStyle: relativeTo.uiTextStyle).scaledValue(for: value, compatibleWith: traits)
    }

    public struct Metrics: Equatable, Sendable {
        public let size: CGFloat
        public let lineHeight: CGFloat
        public let tracking: CGFloat
    }
}

/// 글자 역할입니다. Strong이 붙은 역할은 크기가 아니라 굵기로만 갈립니다.
public struct ManyakTypography: Sendable {
    /// 표지 아래 좁은 글 영역 안의 가장 작은 라벨
    public let labelTiny: ManyakTextStyle
    /// 타임스탬프와 최소 보조 문구
    public let labelSmall: ManyakTextStyle
    /// 버튼과 탭 라벨
    public let labelLarge: ManyakTextStyle
    /// 메타 정보와 보조 설명
    public let bodySmall: ManyakTextStyle
    /// 본문 기본
    public let bodyMedium: ManyakTextStyle
    public let bodyMediumStrong: ManyakTextStyle
    /// 강조 본문과 입력 필드
    public let bodyLarge: ManyakTextStyle
    public let bodyLargeStrong: ManyakTextStyle
    /// 스토리 본문
    public let bodyReading: ManyakTextStyle
    /// 짧은 서사 문장
    public let bodyReadingSmall: ManyakTextStyle
    /// 섹션과 카드 제목
    public let titleMedium: ManyakTextStyle
    public let titleMediumStrong: ManyakTextStyle
    /// 화면 제목
    public let titleLarge: ManyakTextStyle
    /// 온보딩과 랜딩 헤드라인
    public let headlineSmall: ManyakTextStyle
}

extension ManyakTypography {
    static let standard = ManyakTypography(
        labelTiny: .init(.pretendardMedium, size: 11, lineHeight: 14, relativeTo: .caption2),
        labelSmall: .init(.pretendardMedium, size: 12, lineHeight: 16, relativeTo: .caption),
        labelLarge: .init(.pretendardMedium, size: 14, lineHeight: 20, relativeTo: .footnote),
        bodySmall: .init(.pretendardRegular, size: 12, lineHeight: 16, relativeTo: .caption),
        bodyMedium: .init(.pretendardRegular, size: 14, lineHeight: 20, relativeTo: .footnote),
        bodyMediumStrong: .init(.pretendardBold, size: 14, lineHeight: 20, relativeTo: .footnote),
        bodyLarge: .init(.pretendardRegular, size: 16, lineHeight: 24, relativeTo: .callout),
        bodyLargeStrong: .init(.pretendardMedium, size: 16, lineHeight: 24, relativeTo: .callout),
        bodyReading: .init(.maruBuriRegular, size: 16, lineHeight: 28, letterSpacing: -0.02, relativeTo: .callout),
        bodyReadingSmall: .init(
            .maruBuriRegular,
            size: 14,
            lineHeight: 24.5,
            letterSpacing: -0.02,
            relativeTo: .footnote
        ),
        titleMedium: .init(.pretendardMedium, size: 18, lineHeight: 26, relativeTo: .body),
        titleMediumStrong: .init(.pretendardBold, size: 18, lineHeight: 26, relativeTo: .body),
        titleLarge: .init(.pretendardBold, size: 20, lineHeight: 27, relativeTo: .title3),
        headlineSmall: .init(.pretendardBold, size: 24, lineHeight: 30, relativeTo: .title2)
    )
}

extension View {
    /// 글자 역할의 글꼴, 행간과 자간을 현재 글자 크기 설정에 맞춰 적용합니다.
    public func manyakTextStyle(_ style: ManyakTextStyle) -> some View {
        modifier(TextStyleModifier(style: style))
    }
}

private struct TextStyleModifier: ViewModifier {
    let style: ManyakTextStyle
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        let metrics = style.metrics(for: dynamicTypeSize)
        content
            .font(style.font)
            .lineHeight(.exact(points: metrics.lineHeight))
            .tracking(metrics.tracking)
    }
}

extension Font.TextStyle {
    fileprivate var uiTextStyle: UIFont.TextStyle {
        switch self {
        case .largeTitle: .largeTitle
        case .title: .title1
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .subheadline: .subheadline
        case .body: .body
        case .callout: .callout
        case .footnote: .footnote
        case .caption: .caption1
        case .caption2: .caption2
        @unknown default: .body
        }
    }
}
