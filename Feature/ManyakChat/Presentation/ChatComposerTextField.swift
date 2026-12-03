import ManyakDesignSystem
import SwiftUI

enum ChatComposerFocus: Hashable {
    case block(Int)
    case plain
}

/// 입력칸입니다. 안내 문구는 큰 글자에서도 잘리지 않게 입력칸 뒤에 여러 줄로 따로 그립니다.
struct ChatComposerTextField: View {
    @Environment(\.manyakTheme) private var theme

    @Binding var text: String
    var selection: Binding<TextSelection?>?
    let prompt: String
    let lineLimit: Int
    let tint: Color
    let isLocked: Bool
    let focus: FocusState<ChatComposerFocus?>.Binding
    let focusValue: ChatComposerFocus

    init(
        text: Binding<String>,
        selection: Binding<TextSelection?>? = nil,
        prompt: String,
        lineLimit: Int,
        tint: Color,
        isLocked: Bool,
        focus: FocusState<ChatComposerFocus?>.Binding,
        focusValue: ChatComposerFocus
    ) {
        _text = text
        self.selection = selection
        self.prompt = prompt
        self.lineLimit = lineLimit
        self.tint = tint
        self.isLocked = isLocked
        self.focus = focus
        self.focusValue = focusValue
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(prompt)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textDisabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            field
                .lineLimit(1...max(1, lineLimit))
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(isLocked ? theme.colors.textDisabled : tint)
                .focused(focus, equals: focusValue)
                .disabled(isLocked)
                .accessibilityHint(prompt)
        }
        .contentShape(Rectangle())
        .onTapGesture { if !isLocked { focus.wrappedValue = focusValue } }
    }

    @ViewBuilder
    private var field: some View {
        if let selection {
            TextField("", text: $text, selection: selection, axis: .vertical)
        } else {
            TextField("", text: $text, axis: .vertical)
        }
    }
}
