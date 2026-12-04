import SwiftUI

/// "키워드 추가", "인물 추가", "페르소나 추가" 같은 보조 추가 버튼입니다. 키워드 칩과 같은 캡슐에 채움과 `+` 아이콘을 둡니다.
public struct ManyakAddButton: View {
    @Environment(\.manyakTheme) private var theme

    private let label: String
    private let isEnabled: Bool
    private let action: () -> Void

    public init(_ label: String, isEnabled: Bool = true, action: @escaping () -> Void) {
        self.label = label
        self.isEnabled = isEnabled
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            HStack(spacing: theme.spacing.inline) {
                Image(ManyakIcon.add)
                    .resizable()
                    .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyMedium)
                Text(label)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .lineLimit(1)
            }
            .foregroundStyle(isEnabled ? theme.colors.text : theme.colors.textDisabled)
            .padding(.horizontal, theme.spacing.controlHorizontal)
            .padding(.vertical, theme.spacing.controlVertical)
            .frame(minHeight: theme.sizes.input)
            .background(theme.colors.backgroundNeutral, in: theme.shapes.pill)
            .overlay {
                theme.shapes.pill.strokeBorder(theme.colors.border, lineWidth: theme.sizes.borderWidth)
            }
            .contentShape(theme.shapes.pill)
        }
        .buttonStyle(.manyakPressable(theme.shapes.pill))
        .disabled(!isEnabled)
    }
}
