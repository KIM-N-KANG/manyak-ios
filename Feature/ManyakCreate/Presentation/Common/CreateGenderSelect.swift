import ManyakDesignSystem
import SwiftUI

/// 이름 칸 옆의 성별 고르기입니다. 누르면 칸 아래로 드롭다운이 내려오고 지금 값에 체크를 둡니다.
///
/// 옆 이름 입력창과 같은 캡슐, 바탕과 경계입니다. 폭은 줄이 3:2로 나눠 주고 넘치는 글자는 말줄임합니다.
struct CreateGenderSelect<Value: Hashable>: View {
    @Environment(\.manyakTheme) private var theme
    @State private var isPresented = false

    let choices: [ManyakChoice<Value>]
    let selection: Value
    /// 보이는 글자입니다. 고르지 않았으면 자리 표시 문구입니다.
    let text: String
    let isPlaceholder: Bool
    let hasError: Bool
    let isEnabled: Bool
    let onSelect: (Value) -> Void

    var body: some View {
        Button {
            isPresented = true
        } label: {
            HStack(spacing: theme.spacing.inline) {
                Text(text)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(
                        !isEnabled
                            ? theme.colors.textDisabled : isPlaceholder ? theme.colors.textSubtle : theme.colors.text
                    )
                    .lineLimit(1)
                Spacer(minLength: theme.spacing.inline)
                Image(ManyakIcon.chevronDown)
                    .resizable()
                    .renderingMode(.template)
                    .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textSubtle)
                    .rotationEffect(.degrees(isPresented ? 180 : 0))
            }
            .padding(.horizontal, theme.spacing.controlHorizontal)
            // 줄의 높이를 채워 옆 이름 입력창과 높이를 맞춥니다. 줄에 세로 `fixedSize`를 함께 둡니다.
            .frame(maxHeight: .infinity)
            .manyakInputSurface(theme.shapes.pill, hasError: hasError)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(CreateText.text("general_gender"))
        .accessibilityValue(isPlaceholder ? "" : text)
        .manyakDropdown(
            isPresented: $isPresented,
            title: CreateText.text("general_gender"),
            choices: choices,
            selection: selection,
            onSelect: onSelect
        )
    }
}
