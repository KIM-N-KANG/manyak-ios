import ManyakDesignSystem
import SwiftUI
import UIKit

/// 마이 입력 화면들의 입력창입니다. 한 줄과 여러 줄을 같은 방식으로 다룹니다.
///
/// 상한 자르기의 정본은 Store의 `reduce`지만 상태는 Store를 거쳐 늦게 돌아옵니다. 입력창은 자기가 보낸 값의
/// 늦은 반영으로 글자를 되돌리지 않고, 조합 중에는 상태 값으로 덮어쓰지 않습니다. 조합 중인 한글을 덮어쓰면
/// 조합이 끊겨 자모가 따로 들어가기 때문입니다. 조합 여부를 알려면 UIKit 입력창이 필요합니다.
struct MyTextInput: UIViewRepresentable {
    struct Options {
        var isSingleLine = true
        var keyboardType: UIKeyboardType = .default
        var autocapitalization: UITextAutocapitalizationType = .sentences
        var autocorrection: UITextAutocorrectionType = .default
        var textContentType: UITextContentType?
        var returnKey: UIReturnKeyType = .done
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.manyakTheme) private var theme

    let text: String
    let isEditable: Bool
    let accessibilityName: String
    let options: Options
    /// 상태가 받아들이는 값입니다. 입력창은 조합이 끝난 뒤 이 값으로 자릅니다.
    let limited: (String) -> String
    let focusRequest: Int
    @Binding var isFocused: Bool
    let onChange: (String) -> Void
    var onSubmit: (() -> Void)?

    private var style: ManyakTextStyle {
        theme.typography.bodyMedium
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> UITextView {
        let textView = UITextView()
        textView.delegate = context.coordinator
        textView.backgroundColor = .clear
        textView.isScrollEnabled = false
        textView.textContainerInset = .zero
        textView.textContainer.lineFragmentPadding = 0
        textView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        textView.accessibilityLabel = accessibilityName
        textView.tintColor = UIColor(theme.colors.text)
        textView.keyboardType = options.keyboardType
        textView.autocapitalizationType = options.autocapitalization
        textView.autocorrectionType = options.autocorrection
        textView.textContentType = options.textContentType
        textView.returnKeyType = options.returnKey
        textView.text = text
        context.coordinator.lastSent = text
        context.coordinator.acknowledged = text
        context.coordinator.parent = self
        context.coordinator.lastFocusRequest = focusRequest
        apply(to: textView, coordinator: context.coordinator)
        return textView
    }

    func updateUIView(_ textView: UITextView, context: Context) {
        context.coordinator.parent = self
        apply(to: textView, coordinator: context.coordinator)
        context.coordinator.receive(text, in: textView)
        // 응답자 변경은 델리게이트를 바로 불러 초점 바인딩을 쓰므로 화면 갱신이 끝난 뒤에 합니다.
        if isEditable, focusRequest != context.coordinator.lastFocusRequest {
            context.coordinator.lastFocusRequest = focusRequest
            Task { @MainActor [weak textView] in textView?.becomeFirstResponder() }
        }

    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UITextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite else { return nil }
        let fitted = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        // 비어 있으면 UIKit은 행간 없이 글꼴 높이만 잡으므로 자리 표시 문구와 같은 줄 높이를 보장합니다.
        return CGSize(width: width, height: max(fitted.height, style.metrics(for: dynamicTypeSize).lineHeight))
    }

    private func apply(to textView: UITextView, coordinator: Coordinator) {
        if textView.isEditable != isEditable {
            if !isEditable, textView.isFirstResponder {
                // 응답자인 채로 편집을 끄면 키보드가 내려가도 화면의 키보드 여백이 줄지 않아 아래 버튼이 떠 있습니다.
                // 키보드를 먼저 내린 뒤 편집을 끄고, 델리게이트가 초점 바인딩을 쓰므로 화면 갱신이 끝난 뒤에 합니다.
                Task { @MainActor [weak textView] in
                    textView?.resignFirstResponder()
                    textView?.isEditable = false
                }
            } else {
                textView.isEditable = isEditable
            }
        }
        let metrics = style.metrics(for: dynamicTypeSize)
        // 글자마다 속성을 다시 입히면 선택과 자동 수정이 흔들리므로 글자 크기가 바뀔 때만 입힙니다.
        guard metrics != coordinator.appliedMetrics else { return }
        coordinator.appliedMetrics = metrics
        let font = UIFont(name: style.face.rawValue, size: metrics.size) ?? .systemFont(ofSize: metrics.size)
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = metrics.lineHeight
        paragraph.maximumLineHeight = metrics.lineHeight
        coordinator.attributes = [
            .font: font,
            .foregroundColor: UIColor(theme.colors.text),
            .paragraphStyle: paragraph,
            .kern: metrics.tracking,
            // UIKit은 고정 행간에서 남는 높이를 글자 위에 두고 SwiftUI 글자는 줄 위에 붙으므로,
            // 자리 표시 문구와 같은 자리에 그리려면 남는 높이만큼 올립니다.
            .baselineOffset: metrics.lineHeight - font.lineHeight,
        ]
        textView.typingAttributes = coordinator.attributes
        // 조합 중에 글자를 다시 쓰면 조합이 끊기므로 조합이 끝난 뒤 다음 갱신에서 입힙니다.
        guard textView.markedTextRange == nil else {
            coordinator.appliedMetrics = nil
            return
        }
        let selection = textView.selectedRange
        textView.attributedText = NSAttributedString(string: textView.text, attributes: coordinator.attributes)
        textView.selectedRange = selection
    }

    @MainActor
    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: MyTextInput?
        var lastFocusRequest = 0
        var appliedMetrics: ManyakTextStyle.Metrics?
        var attributes: [NSAttributedString.Key: Any] = [:]
        /// 보냈지만 상태에 아직 반영되지 않은 값입니다. 보낸 순서대로 둡니다.
        private var unacknowledged: [String] = []
        /// 상태에서 마지막으로 확인한 값입니다.
        var acknowledged = ""
        /// 상태에 이미 있는 값은 다시 보내지 않습니다.
        var lastSent: String?
        private var isTrimScheduled = false

        private func limited(_ text: String) -> String {
            parent?.limited(text) ?? text
        }

        /// 상태의 값을 받습니다. 입력창이 보낸 값이 늦게 돌아온 것이거나 이미 확인한 값이 다시 그려진 것이면
        /// 입력창을 그대로 두고, 그 밖의 값(입력창 밖에서 바뀐 값)은 조합 중이 아닐 때만 입력창에 씁니다.
        func receive(_ value: String, in textView: UITextView) {
            if let index = unacknowledged.firstIndex(where: { limited($0) == value }) {
                unacknowledged.removeFirst(index + 1)
                acknowledged = value
                return
            }
            guard value != acknowledged, textView.markedTextRange == nil else { return }
            acknowledged = value
            unacknowledged.removeAll()
            lastSent = value
            guard value != textView.text else { return }
            let cursor = min(textView.selectedRange.location, (value as NSString).length)
            textView.attributedText = NSAttributedString(string: value, attributes: attributes)
            textView.selectedRange = NSRange(location: cursor, length: 0)
        }

        func textView(
            _ textView: UITextView,
            shouldChangeTextIn range: NSRange,
            replacementText replacement: String
        ) -> Bool {
            guard parent?.options.isSingleLine == true, replacement.contains(where: \.isNewline) else { return true }
            // 한 줄 입력창의 줄바꿈 키는 입력을 마칩니다. 붙여 넣은 줄바꿈은 공백으로 바꿉니다.
            if replacement == "\n" {
                textView.resignFirstResponder()
                parent?.onSubmit?()
                return false
            }
            let flattened = String(replacement.map { $0.isNewline ? " " : $0 })
            textView.textStorage.replaceCharacters(
                in: range,
                with: NSAttributedString(string: flattened, attributes: attributes)
            )
            textView.selectedRange = NSRange(location: range.location + (flattened as NSString).length, length: 0)
            commit(textView)
            return false
        }

        func textViewDidChange(_ textView: UITextView) {
            commit(textView)
        }

        func textViewDidChangeSelection(_ textView: UITextView) {
            // 조합을 끝내는 동작(다른 곳 누르기, 커서 이동)은 글자 변경 없이 선택 변경으로만 올 수 있습니다.
            commit(textView)
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            parent?.isFocused = true
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            commit(textView)
            parent?.isFocused = false
        }

        private func commit(_ textView: UITextView) {
            // 상태는 상한까지만 받으므로 넘친 값을 그대로 보내도 글자 수와 전송 값은 상한 안입니다.
            send(textView.text)
            guard !isTrimScheduled else { return }
            isTrimScheduled = true
            // 한글 자판은 키 하나를 처리하면서 앞 글자 확정과 새 조합을 차례로 하므로 그 사이의 콜백에서는
            // 조합 표시가 잠깐 비어 있습니다. 그때 자르면 자판이 엉뚱한 글자를 조합 중으로 알고 지웁니다.
            // 키 처리가 끝난 다음 차례에 조합이 없을 때만 입력창을 자릅니다.
            Task { @MainActor [weak textView] in
                self.isTrimScheduled = false
                guard let textView, textView.markedTextRange == nil else { return }
                let limited = self.limited(textView.text)
                guard limited != textView.text else { return }
                let cursor = min(textView.selectedRange.location, (limited as NSString).length)
                textView.attributedText = NSAttributedString(string: limited, attributes: self.attributes)
                textView.selectedRange = NSRange(location: cursor, length: 0)
                self.send(limited)
            }
        }

        private func send(_ text: String) {
            guard text != lastSent else { return }
            lastSent = text
            // 상한에서 넘친 값과 자른 값처럼 상태가 같아지는 값은 돌아오지 않으므로 기다리지 않습니다.
            let expected = limited(text)
            if expected != limited(unacknowledged.last ?? acknowledged) {
                unacknowledged.append(text)
            }
            parent?.onChange(text)
        }
    }
}

/// 라벨, 테두리 상자 안의 입력창과 자리 표시 문구, 오른쪽 아래 글자 수, 상자 아래 안내 또는 오류입니다.
struct MyTextField: View {
    enum Message: Equatable {
        case hint(String)
        case error(String)
    }

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.manyakTheme) private var theme
    @State private var isFocused = false
    @State private var focusRequest = 0

    let label: String
    let text: String
    var placeholder: String?
    var counter: String?
    /// 오류가 있으면 안내 대신 위험색으로 보입니다.
    var message: Message?
    let isEnabled: Bool
    var options = MyTextInput.Options()
    let limited: (String) -> String
    let onChange: (String) -> Void
    var onSubmit: (() -> Void)?
    /// 묶음 제목이 칸 이름을 대신하면 보이는 이름을 숨깁니다. 입력창은 여전히 `label`로 읽힙니다.
    var hidesLabel = false
    /// 칸 아래에 문구를 두지 않고 묶음이 오류를 알릴 때 테두리만 위험색으로 바꿉니다.
    var hasError = false
    /// 비어 있어도 확보하는 줄 수입니다. 긴 글을 받는 칸이 처음부터 넉넉해 보이게 합니다.
    var minimumLines = 1
    /// 입력 상자 오른쪽에 붙는 조작입니다. 입력 상자와 높이를 맞추므로 높이를 채우는 버튼을 둡니다.
    var accessory: AnyView?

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
    }

    private var box: some View {
        VStack(alignment: .trailing, spacing: theme.spacing.inline) {
            // 자리 표시 문구도 같은 칸에 두어 큰 글자에서 여러 줄이 되어도 잘리지 않게 합니다.
            ZStack(alignment: .topLeading) {
                if text.isEmpty, let placeholder {
                    Text(placeholder)
                        .manyakTextStyle(theme.typography.bodyMedium)
                        .foregroundStyle(theme.colors.textSubtlest)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityHidden(true)
                }
                MyTextInput(
                    text: text,
                    isEditable: isEnabled,
                    accessibilityName: label,
                    options: options,
                    limited: limited,
                    focusRequest: focusRequest,
                    isFocused: $isFocused,
                    onChange: onChange,
                    onSubmit: onSubmit
                )
            }
            .frame(
                minHeight: minimumLines > 1
                    ? theme.typography.bodyMedium.metrics(for: dynamicTypeSize).lineHeight * CGFloat(minimumLines)
                    : nil,
                alignment: .topLeading
            )
            if let counter {
                Text(counter)
                    .manyakTextStyle(theme.typography.bodySmall)
                    .foregroundStyle(theme.colors.textSubtle)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, theme.spacing.controlHorizontal)
        .padding(.vertical, theme.spacing.controlVertical)
        // 옆 조작이 더 높으면 테두리 상자도 그 높이까지 늘어납니다.
        .frame(minHeight: theme.sizes.input, maxHeight: accessory == nil ? nil : .infinity)
        .background(theme.colors.surfaceRaised, in: theme.shapes.control)
        .overlay {
            theme.shapes.control.strokeBorder(borderColor, lineWidth: theme.sizes.inputBorderWidth)
        }
        .contentShape(theme.shapes.control)
        // 입력창 바깥 여백을 눌러도 입력을 시작합니다.
        .onTapGesture {
            if isEnabled { focusRequest += 1 }
        }
    }

    private var borderColor: Color {
        if hasError { return theme.colors.borderDanger }
        if case .error = message { return theme.colors.borderDanger }
        return isFocused ? theme.colors.borderInput : theme.colors.border
    }
}
