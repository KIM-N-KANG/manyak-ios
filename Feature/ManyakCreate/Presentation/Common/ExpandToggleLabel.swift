import ManyakDesignSystem
import SwiftUI

/// 여닫는 글자 버튼의 문구와 꺾쇠입니다. 스토리라인 상자와 접는 항목 머리 줄이 같이 씁니다.
///
/// 문구 하나의 글자를 애니메이션 안에서 바꾸면 새 글자는 처음부터 최종 자리에 그려지고 옛 글자만 움직이며 흐려집니다.
/// 그래서 두 문구를 한 자리에 겹쳐 두고 투명도만 바꿉니다. 폭은 긴 문구에 맞춰 고정되고, 문구와 꺾쇠는 한 줄로
/// 함께 옮겨집니다.
struct ExpandToggleLabel: View {
    @Environment(\.manyakTheme) private var theme
    let expandTitle: String
    let collapseTitle: String
    let isExpanded: Bool
    let style: ManyakTextStyle
    let iconSize: CGFloat

    var body: some View {
        HStack(spacing: theme.spacing.inline) {
            ZStack(alignment: .trailing) {
                Text(expandTitle).opacity(isExpanded ? 0 : 1)
                Text(collapseTitle).opacity(isExpanded ? 1 : 0)
            }
            .manyakTextStyle(style)
            .lineLimit(1)
            .fixedSize()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(isExpanded ? collapseTitle : expandTitle)
            Image(ManyakIcon.chevronDown)
                .resizable()
                .renderingMode(.template)
                .manyakIconFrame(iconSize, scaledLike: style)
                .rotationEffect(.degrees(isExpanded ? 180 : 0))
        }
    }
}
