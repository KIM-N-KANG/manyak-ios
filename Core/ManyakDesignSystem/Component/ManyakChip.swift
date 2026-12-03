import SwiftUI

/// 눌러 고르는 짧은 글자 칩의 버튼 스타일입니다. 흰 바탕(surfaceRaised)에 연한 테두리(border)를 두른 캡슐이고
/// 제작의 키워드 칩과 같은 크기입니다. 글자 모양은 라벨이 정하고 눌림은 시스템 `.plain`이 줍니다.
public struct ManyakChipStyle: PrimitiveButtonStyle {
    public func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role, action: configuration.trigger) {
            ChipBody(label: configuration.label)
        }
        .buttonStyle(.plain)
    }
}

extension PrimitiveButtonStyle where Self == ManyakChipStyle {
    /// 흰 바탕과 연한 테두리의 캡슐 칩입니다.
    public static var manyakChip: ManyakChipStyle { ManyakChipStyle() }
}

private struct ChipBody<Label: View>: View {
    @Environment(\.manyakTheme) private var theme

    let label: Label

    var body: some View {
        label
            .padding(.horizontal, theme.spacing.controlHorizontal)
            .padding(.vertical, theme.spacing.controlVertical)
            .frame(minHeight: theme.sizes.input)
            .background(theme.colors.surfaceRaised, in: theme.shapes.pill)
            .overlay {
                theme.shapes.pill.strokeBorder(theme.colors.border, lineWidth: theme.sizes.borderWidth)
            }
            .contentShape(theme.shapes.pill)
            .manyakMinimumTouchTarget()
    }
}
