import SwiftUI
import UIKit

/// 목록 행의 제목과 제목 바로 뒤 안 읽음 점입니다. 공지 목록과 알림함이 씁니다.
///
/// 기본 글자 크기에서는 제목을 한 줄로 줄이고 점은 제목과 별도 요소라 말줄임에 잘리지 않습니다.
/// 접근성 크기에서는 한 줄에 몇 글자 들어가지 않으므로 줄을 자르지 않고, 점은 제목 첫 줄의 글자 높이 가운데에 둡니다.
/// 점은 제목 글자와 같은 비율로 커져 기본 크기에서는 unreadDotInline 그대로입니다.
public struct ManyakUnreadTitle: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let title: String
    private let style: ManyakTextStyle
    private let color: Color
    private let unreadLabel: String?

    /// - Parameter unreadLabel: 안 읽었으면 점을 두고 VoiceOver가 이 이름으로 읽습니다. 읽었으면 `nil`입니다.
    public init(_ title: String, style: ManyakTextStyle, color: Color, unreadLabel: String?) {
        self.title = title
        self.style = style
        self.color = color
        self.unreadLabel = unreadLabel
    }

    public var body: some View {
        let unfolds = dynamicTypeSize.isAccessibilitySize
        HStack(alignment: unfolds ? .firstTextBaseline : .center, spacing: theme.spacing.inline) {
            Text(title)
                .manyakTextStyle(style)
                .foregroundStyle(color)
                .lineLimit(unfolds ? nil : 1)
            if let unreadLabel {
                let side = style.scaled(theme.sizes.unreadDotInline, for: dynamicTypeSize)
                Circle()
                    .fill(theme.colors.backgroundDangerBold)
                    .frame(width: side, height: side)
                    .alignmentGuide(.firstTextBaseline) { dot in
                        dot[VerticalAlignment.center] + capHeight / 2
                    }
                    .accessibilityLabel(unreadLabel)
            }
        }
    }

    /// 제목 글꼴의 대문자 높이입니다. 점 가운데를 첫 줄 기준선에서 이 높이의 절반 위에 둡니다.
    private var capHeight: CGFloat {
        let size = style.metrics(for: dynamicTypeSize).size
        return UIFont(name: style.face.rawValue, size: size)?.capHeight ?? size * 0.7
    }
}
