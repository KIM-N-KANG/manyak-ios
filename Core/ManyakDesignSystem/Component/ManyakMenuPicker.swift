import SwiftUI

/// 하나 고르기의 선택지 하나입니다.
public struct ManyakChoice<Value: Hashable>: Identifiable {
    public let value: Value
    public let label: String

    public var id: Value { value }

    public init(_ value: Value, label: String) {
        self.value = value
        self.label = label
    }
}

/// 선택지 아래에 구분해 붙이는 동작 항목입니다(예: 페르소나 생성하기). 고른 값을 바꾸지 않습니다.
public struct ManyakChoiceAction {
    public let label: String
    public let icon: ManyakIcon
    public let action: () -> Void

    public init(_ label: String, icon: ManyakIcon, action: @escaping () -> Void) {
        self.label = label
        self.icon = icon
        self.action = action
    }
}

/// 값 하나를 고르는 시스템 메뉴입니다. `label`을 누르면 시스템 메뉴가 열리고 지금 값에 체크가 붙습니다.
///
/// 메뉴의 체크와 아이콘은 브랜드색이 아니라 글자색입니다. `action`은 선택지 아래 따로 묶어 두고 메뉴가 닫힌 뒤 불립니다.
public struct ManyakMenuPicker<Value: Hashable, Label: View>: View {
    @Environment(\.manyakTheme) private var theme

    private let title: String
    private let choices: [ManyakChoice<Value>]
    private let selection: Value
    private let onSelect: (Value) -> Void
    private let action: ManyakChoiceAction?
    private let label: Label

    /// - Parameter title: 무엇을 고르는지입니다. 칸의 VoiceOver 이름이 됩니다.
    public init(
        _ title: String,
        choices: [ManyakChoice<Value>],
        selection: Value,
        action: ManyakChoiceAction? = nil,
        onSelect: @escaping (Value) -> Void,
        @ViewBuilder label: () -> Label
    ) {
        self.title = title
        self.choices = choices
        self.selection = selection
        self.onSelect = onSelect
        self.action = action
        self.label = label()
    }

    public var body: some View {
        Menu {
            Picker(title, selection: Binding(get: { selection }, set: { if $0 != selection { onSelect($0) } })) {
                ForEach(choices) { choice in
                    Text(choice.label).tag(choice.value)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            if let action {
                Section {
                    Button(action: action.action) {
                        SwiftUI.Label {
                            Text(action.label)
                        } icon: {
                            Image(action.icon).renderingMode(.template)
                        }
                    }
                }
            }
        } label: {
            label
        }
        .tint(theme.colors.text)
        .accessibilityLabel(title)
        .accessibilityValue(choices.first { $0.value == selection }?.label ?? "")
    }
}

/// 폼 안의 하나 고르기 칸입니다. 옆 입력창과 같은 캡슐 입력 표면에 고른 값과 위아래 꺾쇠를 두고, 누르면 시스템 메뉴가
/// 열립니다. 고르지 않았으면 `text`에 자리 표시 문구를 넘기고 `isPlaceholder`를 켭니다. 넘치는 글자는 말줄임합니다.
///
/// 높이는 입력창 최소 높이이고, 같은 줄의 입력창이 더 높으면 줄의 높이를 채웁니다(줄에 세로 `fixedSize`를 둡니다).
public struct ManyakSelectField<Value: Hashable>: View {
    @Environment(\.manyakTheme) private var theme

    private let title: String
    private let choices: [ManyakChoice<Value>]
    private let selection: Value
    private let text: String
    private let isPlaceholder: Bool
    private let hasError: Bool
    private let isEnabled: Bool
    private let action: ManyakChoiceAction?
    private let onSelect: (Value) -> Void

    public init(
        _ title: String,
        choices: [ManyakChoice<Value>],
        selection: Value,
        text: String,
        isPlaceholder: Bool = false,
        hasError: Bool = false,
        isEnabled: Bool = true,
        action: ManyakChoiceAction? = nil,
        onSelect: @escaping (Value) -> Void
    ) {
        self.title = title
        self.choices = choices
        self.selection = selection
        self.text = text
        self.isPlaceholder = isPlaceholder
        self.hasError = hasError
        self.isEnabled = isEnabled
        self.action = action
        self.onSelect = onSelect
    }

    public var body: some View {
        ManyakMenuPicker(title, choices: choices, selection: selection, action: action, onSelect: onSelect) {
            HStack(spacing: theme.spacing.inline) {
                Text(text)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(textColor)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Image(ManyakIcon.chevronExpandY)
                    .resizable()
                    .renderingMode(.template)
                    .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyMedium)
                    .foregroundStyle(isEnabled ? theme.colors.textSubtle : theme.colors.textDisabled)
            }
            .padding(.horizontal, theme.spacing.controlHorizontal)
            .padding(.vertical, theme.spacing.controlVertical)
            .frame(minHeight: theme.sizes.input, maxHeight: .infinity)
            .manyakInputSurface(theme.shapes.pill, hasError: hasError)
            .contentShape(theme.shapes.pill)
        }
        .manyakMinimumTouchTarget()
        .disabled(!isEnabled)
    }

    private var textColor: Color {
        if !isEnabled { return theme.colors.textDisabled }
        return isPlaceholder ? theme.colors.textSubtle : theme.colors.text
    }
}
