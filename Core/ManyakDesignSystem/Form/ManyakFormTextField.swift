import SwiftUI
import UIKit

/// 폼 화면의 입력창입니다. 이름표, 입력 상자와 글자 수, 상자 아래 안내 또는 오류를 둡니다.
///
/// 한 줄 입력은 캡슐, 여러 줄 입력은 큰 둥근 사각형이고 표면은 `manyakInputSurface`입니다. 상한 자르기의 정본은 Store의 `reduce`지만 상태는
/// Store를 거쳐 늦게 돌아오므로 입력창이 글자를 갖고 Store에는 바뀐 값만 보냅니다. 늦게 돌아온 자기 값으로 글자를
/// 되돌리면 조합 중인 한글이 끊겨 자모가 따로 들어가기 때문입니다.
public struct ManyakFormTextField: View {
    public enum Message: Equatable {
        case hint(String)
        case error(String)
    }

    public struct Options {
        public var isSingleLine = true
        public var keyboardType: UIKeyboardType = .default
        public var autocapitalization: TextInputAutocapitalization = .sentences
        public var disablesAutocorrection = false
        public var textContentType: UITextContentType?

        public init(
            isSingleLine: Bool = true,
            keyboardType: UIKeyboardType = .default,
            autocapitalization: TextInputAutocapitalization = .sentences,
            disablesAutocorrection: Bool = false,
            textContentType: UITextContentType? = nil
        ) {
            self.isSingleLine = isSingleLine
            self.keyboardType = keyboardType
            self.autocapitalization = autocapitalization
            self.disablesAutocorrection = disablesAutocorrection
            self.textContentType = textContentType
        }
    }

    /// 화면이 입력창 사이로 초점을 옮겨야 할 때 넘기는 초점 상태와 이 입력창의 값입니다.
    public struct Focus {
        let binding: FocusState<AnyHashable?>.Binding
        let id: AnyHashable

        public init(_ binding: FocusState<AnyHashable?>.Binding, id: AnyHashable) {
            self.binding = binding
            self.id = id
        }
    }

    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakFormScroller) private var scroller
    @FocusState private var isFocused: Bool
    @State private var draft: String
    @State private var sync = ManyakTextSync()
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
    /// 없으면 입력창이 자기 초점을 가집니다.
    let focus: Focus?

    public init(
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
        accessory: AnyView? = nil,
        focus: Focus? = nil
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
        self.focus = focus
        _draft = State(initialValue: text)
    }

    public var body: some View {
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
        .onChange(of: draft) { _, new in edited(new) }
        .onChange(of: text) { _, value in
            if let shown = sync.receive(value, displayed: draft) { draft = shown }
        }
        .onChange(of: hasFocus) { _, focused in scroller?.focusChanged(scrollID, focused) }
        .onChange(of: isEnabled) { _, enabled in
            if !enabled { setFocus(false) }
        }
        .onChange(of: message) { _, message in
            // 큰 글자에서 키보드가 떠 있으면 새 오류 문구가 가려지므로 칸 끝까지 보이게 합니다.
            if case .error = message { scroller?.reveal(scrollID) }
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

    /// 한 줄 입력은 시스템 `prompt`로 자리 표시 문구를 두어 입력 글자와 같은 줄에 맞춥니다. 여러 줄 입력은 시스템
    /// `prompt`가 문구를 세 줄에서 자르므로 같은 칸에 따로 그립니다. `Text`는 입력창과 줄 높이 계산이 달라 문구가
    /// 입력 글자보다 위에 놓이므로, 누를 수 없는 같은 입력창으로 그려 줄 위치와 줄바꿈을 입력한 글자와 맞춥니다.
    @ViewBuilder private var field: some View {
        if options.isSingleLine {
            input(prompt: placeholder.map { Text($0).foregroundStyle(theme.colors.textSubtle) })
        } else {
            ZStack(alignment: .topLeading) {
                if draft.isEmpty, let placeholder {
                    TextField(text: .constant(placeholder), axis: .vertical) { EmptyView() }
                        .manyakTextStyle(theme.typography.bodyMedium)
                        // 입력창 바탕 위에서 4.5:1을 넘도록 textSubtlest 대신 textSubtle을 씁니다.
                        .foregroundStyle(theme.colors.textSubtle)
                        // 하드웨어 키보드의 Tab이나 전체 키보드 접근으로도 포커스를 받지 않게 합니다.
                        .disabled(true)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                input(prompt: nil)
            }
        }
    }

    private func input(prompt: Text?) -> some View {
        // 제목은 VoiceOver 이름으로만 씁니다. prompt가 없으면 시스템이 제목을 자리 표시로 보이므로 빈 문구를 줍니다.
        TextField(
            text: $draft,
            prompt: prompt ?? Text(verbatim: ""),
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
        .modifier(FocusBinding(focus: focus, isFocused: $isFocused))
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
            .manyakInputSurface(shape, hasError: hasError || isErrorMessage)
            // 입력창 바깥 여백을 눌러도 입력을 시작합니다.
            .onTapGesture {
                if isEnabled { setFocus(true) }
            }
    }

    private var isErrorMessage: Bool {
        if case .error = message { return true }
        return false
    }

    private var hasFocus: Bool {
        focus.map { $0.binding.wrappedValue == $0.id } ?? isFocused
    }

    private func setFocus(_ value: Bool) {
        guard let focus else {
            isFocused = value
            return
        }
        if value {
            focus.binding.wrappedValue = focus.id
        } else if focus.binding.wrappedValue == focus.id {
            focus.binding.wrappedValue = nil
        }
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

extension View {
    /// 입력창과 그 옆 선택 상자의 표면입니다. 키워드 칩처럼 흰 바탕에 옅은 경계를 두르고 오류일 때만 경계가
    /// 위험색입니다. 포커스는 커서로 드러나므로 경계를 바꾸지 않습니다.
    public func manyakInputSurface(_ shape: some InsettableShape, hasError: Bool = false) -> some View {
        modifier(ManyakInputSurface(shape: shape, hasError: hasError))
    }
}

private struct ManyakInputSurface<S: InsettableShape>: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    let shape: S
    let hasError: Bool

    func body(content: Content) -> some View {
        content
            .frame(minHeight: theme.sizes.input)
            .background(theme.colors.surfaceRaised, in: shape)
            .overlay {
                shape.strokeBorder(
                    hasError ? theme.colors.borderDanger : theme.colors.border,
                    lineWidth: theme.sizes.inputBorderWidth
                )
            }
            .contentShape(shape)
    }
}

/// 입력 글자의 초점을 입력창 자신이나 화면이 넘긴 초점 상태에 묶습니다.
private struct FocusBinding: ViewModifier {
    let focus: ManyakFormTextField.Focus?
    let isFocused: FocusState<Bool>.Binding

    func body(content: Content) -> some View {
        if let focus {
            content.focused(focus.binding, equals: focus.id)
        } else {
            content.focused(isFocused)
        }
    }
}

/// 입력창이 가진 글자와 상태 값을 맞춥니다.
///
/// 입력창이 보낸 값은 Store를 거쳐 늦게 돌아오므로, 돌아온 값이 보낸 값이면 입력창을 그대로 둡니다.
/// 보낸 적 없는 값(불러온 값, 등록 뒤 비우기처럼 입력창 밖에서 바뀐 값)만 입력창에 씁니다.
public struct ManyakTextSync: Equatable {
    /// 보냈지만 상태에 아직 반영되지 않은 값입니다. 보낸 순서대로 둡니다.
    private var pending: [String] = []

    public init() {}

    /// 입력창의 값을 보낼지 정합니다. 상태나 마지막으로 보낸 값과 같으면 보내지 않습니다.
    public mutating func shouldSend(_ value: String, current: String) -> Bool {
        guard value != (pending.last ?? current) else { return false }
        pending.append(value)
        return true
    }

    /// 상태의 새 값을 받습니다. 입력창에 새로 써야 하면 그 값을 돌려줍니다.
    public mutating func receive(_ value: String, displayed: String) -> String? {
        if let index = pending.firstIndex(of: value) {
            pending.removeFirst(index + 1)
            return nil
        }
        pending.removeAll()
        return value == displayed ? nil : value
    }
}
