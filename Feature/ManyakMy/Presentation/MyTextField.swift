import ManyakDesignSystem
import SwiftUI
import UIKit

/// 마이 입력 화면들의 입력창입니다. 이름표, 입력 상자와 글자 수, 상자 아래 안내 또는 오류를 둡니다.
///
/// 한 줄 입력은 캡슐, 여러 줄 입력은 큰 둥근 사각형입니다. 상한 자르기의 정본은 Store의 `reduce`지만 상태는
/// Store를 거쳐 늦게 돌아오므로 입력창이 글자를 갖고 Store에는 바뀐 값만 보냅니다. 늦게 돌아온 자기 값으로 글자를
/// 되돌리면 조합 중인 한글이 끊겨 자모가 따로 들어가기 때문입니다.
struct MyTextField: View {
    enum Message: Equatable {
        case hint(String)
        case error(String)
    }

    struct Options {
        var isSingleLine = true
        var keyboardType: UIKeyboardType = .default
        var autocapitalization: TextInputAutocapitalization = .sentences
        var disablesAutocorrection = false
        var textContentType: UITextContentType?
    }

    @Environment(\.manyakTheme) private var theme
    @Environment(\.myFormScroller) private var scroller
    @FocusState private var isFocused: Bool
    @State private var draft: String
    @State private var sync = MyTextSync()
    @State private var scrollID = UUID()

    let label: String
    let text: String
    let placeholder: String?
    let counter: String?
    /// 오류가 있으면 안내 대신 위험색으로 보입니다.
    let message: Message?
    let isEnabled: Bool
    let options: Options
    /// 상태가 받아들이는 값입니다. 입력창은 이 값으로 자른 글자를 보이고 보냅니다.
    let limited: (String) -> String
    let onChange: (String) -> Void
    let onSubmit: (() -> Void)?
    /// 묶음 제목이 칸 이름을 대신하면 보이는 이름을 숨깁니다. 입력창은 여전히 `label`로 읽힙니다.
    let hidesLabel: Bool
    /// 칸 아래에 문구를 두지 않고 묶음이 오류를 알릴 때 테두리만 위험색으로 바꿉니다.
    let hasError: Bool
    /// 비어 있어도 확보하는 줄 수입니다. 긴 글을 받는 칸이 처음부터 넉넉해 보이게 합니다.
    let minimumLines: Int
    /// 입력 상자 오른쪽에 붙는 조작입니다. 입력 상자와 높이를 맞추므로 높이를 채우는 버튼을 둡니다.
    let accessory: AnyView?

    init(
        label: String,
        text: String,
        placeholder: String? = nil,
        counter: String? = nil,
        message: Message? = nil,
        isEnabled: Bool,
        options: Options = Options(),
        limited: @escaping (String) -> String,
        onChange: @escaping (String) -> Void,
        onSubmit: (() -> Void)? = nil,
        hidesLabel: Bool = false,
        hasError: Bool = false,
        minimumLines: Int = 1,
        accessory: AnyView? = nil
    ) {
        self.label = label
        self.text = text
        self.placeholder = placeholder
        self.counter = counter
        self.message = message
        self.isEnabled = isEnabled
        self.options = options
        self.limited = limited
        self.onChange = onChange
        self.onSubmit = onSubmit
        self.hidesLabel = hidesLabel
        self.hasError = hasError
        self.minimumLines = minimumLines
        self.accessory = accessory
        _draft = State(initialValue: text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            if !hidesLabel {
                Text(label)
                    .manyakTextStyle(theme.typography.labelLarge)
                    .foregroundStyle(theme.colors.text)
                    .accessibilityHidden(true)
            }
            if let accessory {
                HStack(spacing: theme.spacing.compact) {
                    box
                    accessory
                }
                .fixedSize(horizontal: false, vertical: true)
            } else {
                box
            }
            if let message {
                switch message {
                case .hint(let text):
                    Text(text)
                        .manyakTextStyle(theme.typography.bodySmall)
                        .foregroundStyle(theme.colors.textSubtle)
                case .error(let text):
                    Text(text)
                        .manyakTextStyle(theme.typography.bodySmall)
                        .foregroundStyle(theme.colors.textDanger)
                }
            }
        }
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .global)
        } action: { frame in
            scroller?.frameChanged(scrollID, frame)
        }
        .id(scrollID)
        .onChange(of: draft) { _, new in edited(new) }
        .onChange(of: text) { _, value in
            if let shown = sync.receive(value, displayed: draft) { draft = shown }
        }
        .onChange(of: isFocused) { _, focused in
            // 여러 줄 칸은 키보드 위에 완료 버튼 막대를 띄우므로 그 높이만큼 칸을 더 올려 보입니다.
            let keyboardBar = options.isSingleLine ? 0 : theme.sizes.control + theme.spacing.compact
            scroller?.focusChanged(scrollID, focused, keyboardBar)
        }
        .onChange(of: isEnabled) { _, enabled in
            if !enabled { isFocused = false }
        }
        .onChange(of: message) { _, message in
            // 큰 글자에서 키보드가 떠 있으면 새 오류 문구가 가려지므로 칸 끝까지 보이게 합니다.
            if case .error = message { scroller?.reveal(scrollID) }
        }
        .toolbar {
            // 여러 줄 입력의 리턴 키는 줄을 바꾸므로 키보드 바로 위에 완료 버튼을 둡니다. 헤더 오른쪽 강조 버튼은
            // 저장으로 읽혀 하단의 제출 버튼과 헷갈리므로 쓰지 않습니다.
            if isFocused, !options.isSingleLine {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button(MyText.keyboardDone) { isFocused = false }
                }
            }
        }
    }

    @ViewBuilder private var box: some View {
        if options.isSingleLine {
            decorated(
                HStack(spacing: theme.spacing.compact) {
                    field
                    counterText
                },
                in: theme.shapes.pill
            )
        } else {
            decorated(
                VStack(alignment: .trailing, spacing: theme.spacing.inline) {
                    field
                    counterText
                },
                in: theme.shapes.textArea
            )
        }
    }

    /// 자리 표시 문구는 시스템 `prompt`가 여러 줄 문구를 세 줄에서 자르므로 같은 칸에 따로 그립니다.
    private var field: some View {
        ZStack(alignment: .topLeading) {
            if draft.isEmpty, let placeholder {
                Text(placeholder)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    // 입력창 바탕 위에서 4.5:1을 넘도록 textSubtlest 대신 textSubtle을 씁니다.
                    .foregroundStyle(theme.colors.textSubtle)
                    .lineLimit(options.isSingleLine ? 1 : nil)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityHidden(true)
            }
            input
        }
    }

    private var input: some View {
        // 제목은 VoiceOver 이름으로만 쓰고 빈 prompt로 시스템 자리 표시를 비웁니다.
        TextField(
            text: $draft,
            prompt: Text(verbatim: ""),
            axis: options.isSingleLine ? .horizontal : .vertical
        ) {
            Text(label)
        }
        .lineLimit(options.isSingleLine ? 1...1 : max(minimumLines, 1)...Int.max)
        .manyakTextStyle(theme.typography.bodyMedium)
        .foregroundStyle(theme.colors.text)
        .tint(theme.colors.text)
        .keyboardType(options.keyboardType)
        .textInputAutocapitalization(options.autocapitalization)
        .autocorrectionDisabled(options.disablesAutocorrection)
        .textContentType(options.textContentType)
        .submitLabel(options.isSingleLine ? .done : .return)
        .onSubmit { onSubmit?() }
        .focused($isFocused)
        .disabled(!isEnabled)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var counterText: some View {
        if let counter {
            Text(counter)
                .manyakTextStyle(theme.typography.bodySmall)
                .foregroundStyle(theme.colors.textSubtle)
                .fixedSize()
                .accessibilityHidden(true)
        }
    }

    private func decorated(_ content: some View, in shape: some InsettableShape) -> some View {
        content
            .padding(.horizontal, theme.spacing.controlHorizontal)
            .padding(.vertical, theme.spacing.controlVertical)
            // 옆 조작이 더 높으면 입력 상자도 그 높이까지 늘어납니다.
            .frame(minHeight: theme.sizes.input, maxHeight: accessory == nil ? nil : .infinity)
            .background(theme.colors.backgroundInput, in: shape)
            .overlay { shape.strokeBorder(borderColor, lineWidth: theme.sizes.inputBorderWidth) }
            .contentShape(shape)
            // 입력창 바깥 여백을 눌러도 입력을 시작합니다.
            .onTapGesture {
                if isEnabled { isFocused = true }
            }
    }

    private var borderColor: Color {
        if hasError { return theme.colors.borderDanger }
        if case .error = message { return theme.colors.borderDanger }
        return isFocused ? theme.colors.borderInput : .clear
    }

    private func edited(_ new: String) {
        let value = limited(new)
        guard value == new else {
            // 자른 값을 다시 쓰면 그 변경으로 한 번 더 불리고 그때 보냅니다.
            draft = value
            return
        }
        if sync.shouldSend(value, current: text) { onChange(value) }
    }
}

/// 입력창이 가진 글자와 상태 값을 맞춥니다.
///
/// 입력창이 보낸 값은 Store를 거쳐 늦게 돌아오므로, 돌아온 값이 보낸 값이면 입력창을 그대로 둡니다.
/// 보낸 적 없는 값(불러온 값, 등록 뒤 비우기처럼 입력창 밖에서 바뀐 값)만 입력창에 씁니다.
struct MyTextSync: Equatable {
    /// 보냈지만 상태에 아직 반영되지 않은 값입니다. 보낸 순서대로 둡니다.
    private var pending: [String] = []

    /// 입력창의 값을 보낼지 정합니다. 상태나 마지막으로 보낸 값과 같으면 보내지 않습니다.
    mutating func shouldSend(_ value: String, current: String) -> Bool {
        guard value != (pending.last ?? current) else { return false }
        pending.append(value)
        return true
    }

    /// 상태의 새 값을 받습니다. 입력창에 새로 써야 하면 그 값을 돌려줍니다.
    mutating func receive(_ value: String, displayed: String) -> String? {
        if let index = pending.firstIndex(of: value) {
            pending.removeFirst(index + 1)
            return nil
        }
        pending.removeAll()
        return value == displayed ? nil : value
    }
}
