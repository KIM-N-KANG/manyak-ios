import SwiftUI

/// 눌러 고르는 짧은 글자 칩의 버튼 스타일입니다. 흰 바탕(surfaceRaised)에 연한 테두리(border)를 두른 캡슐이고
/// 고른 칩은 Android와 같은 옅은 브랜드 바탕(backgroundBrandSubtle), 브랜드 테두리(borderBrand)와 브랜드 글자(textBrand)입니다.
/// 글자색은 칩이 정하고(고름, 비활성, 오류 순) 글자 모양은 라벨이 정합니다. 눌림은 시스템 `.plain`이 줍니다.
/// 선택 변화가 곧 반응이라 눌림 덮개를 따로 두지 않습니다.
public struct ManyakChipStyle: PrimitiveButtonStyle {
    let isSelected: Bool
    let fillsWidth: Bool

    public func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role, action: configuration.trigger) {
            ChipBody(label: configuration.label, isSelected: isSelected, fillsWidth: fillsWidth)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

extension PrimitiveButtonStyle where Self == ManyakChipStyle {
    /// 흰 바탕과 연한 테두리의 캡슐 칩입니다.
    public static var manyakChip: ManyakChipStyle { ManyakChipStyle(isSelected: false, fillsWidth: false) }

    /// 고를 수 있는 칩입니다.
    ///
    /// - Parameters:
    ///   - isSelected: 고른 칩이면 `true`. 바탕과 테두리가 고른 상태 색이 되고 VoiceOver가 선택됨으로 읽습니다.
    ///   - fillsWidth: 폭을 채우고 긴 문구를 여러 줄로 다 보이는 칩이면 `true`. 캡슐 대신 둥근 사각형입니다.
    public static func manyakChip(isSelected: Bool, fillsWidth: Bool = false) -> ManyakChipStyle {
        ManyakChipStyle(isSelected: isSelected, fillsWidth: fillsWidth)
    }
}

extension View {
    /// 누를 수 없는 칩입니다. 고른 키워드를 보여 주기만 하는 자리처럼 버튼이 아닌 곳에 씁니다.
    public func manyakChip(isSelected: Bool = false) -> some View {
        modifier(StaticChip(isSelected: isSelected))
    }

    /// 칩의 캡슐 바탕, 테두리와 글자색만 그립니다. 칩 안에 지우기 버튼을 함께 두는 것처럼 안쪽 여백을 직접 정하는 칩에 씁니다.
    ///
    /// - Parameter hasError: 고르지 않은 칩에 입력 오류가 있으면 `true`. 테두리와 글자가 위험색이 됩니다.
    public func manyakChipSurface(isSelected: Bool = false, hasError: Bool = false) -> some View {
        modifier(PillChipSurface(isSelected: isSelected, hasError: hasError))
    }
}

private struct PillChipSurface: ViewModifier {
    @Environment(\.manyakTheme) private var theme

    let isSelected: Bool
    let hasError: Bool

    func body(content: Content) -> some View {
        content.modifier(ChipSurface(isSelected: isSelected, hasError: hasError, shape: theme.shapes.pill))
    }
}

private struct ChipBody<Label: View>: View {
    @Environment(\.manyakTheme) private var theme

    let label: Label
    let isSelected: Bool
    let fillsWidth: Bool

    var body: some View {
        if fillsWidth {
            chip(label.frame(maxWidth: .infinity, alignment: .leading), in: theme.shapes.control)
        } else {
            chip(label, in: theme.shapes.pill)
        }
    }

    private func chip(_ content: some View, in shape: some InsettableShape) -> some View {
        content
            .modifier(ChipPadding())
            .modifier(ChipSurface(isSelected: isSelected, hasError: false, shape: shape))
            .contentShape(shape)
            .manyakMinimumTouchTarget()
    }
}

private struct StaticChip: ViewModifier {
    let isSelected: Bool

    func body(content: Content) -> some View {
        content
            .modifier(ChipPadding())
            .manyakChipSurface(isSelected: isSelected)
    }
}

private struct ChipPadding: ViewModifier {
    @Environment(\.manyakTheme) private var theme

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, theme.spacing.controlHorizontal)
            .padding(.vertical, theme.spacing.controlVertical)
            .frame(minHeight: theme.sizes.input)
    }
}

private struct ChipSurface<S: InsettableShape>: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    let isSelected: Bool
    let hasError: Bool
    let shape: S

    func body(content: Content) -> some View {
        content
            .foregroundStyle(foreground)
            .background(isSelected ? theme.colors.backgroundBrandSubtle : theme.colors.surfaceRaised, in: shape)
            .overlay { shape.strokeBorder(border, lineWidth: theme.sizes.borderWidth) }
    }

    private var foreground: Color {
        if isSelected { return theme.colors.textBrand }
        if !isEnabled { return theme.colors.textDisabled }
        return hasError ? theme.colors.textDanger : theme.colors.text
    }

    private var border: Color {
        if isSelected { return theme.colors.borderBrand }
        return hasError ? theme.colors.borderDanger : theme.colors.border
    }
}
