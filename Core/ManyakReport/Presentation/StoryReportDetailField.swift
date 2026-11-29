import ManyakDesignSystem
import SwiftUI
import UIKit

/// 신고 상세 입력창과 글자 수입니다.
///
/// 상한 자르기의 정본은 신고 상태의 `reduce`지만 상태는 Store를 거쳐 늦게 돌아옵니다.
/// 입력창은 자기가 보낸 값의 늦은 반영으로 글자를 되돌리지 않고, 조합 중에는 상태 값으로 덮어쓰지 않습니다.
/// 조합 중인 한글을 덮어쓰면 조합이 끊겨 자모가 따로 들어가기 때문입니다.
struct StoryReportDetailField: View {
    @Environment(\.manyakTheme) private var theme
    @State private var isFocused = false
    @State private var focusRequest = 0

    let detail: String
    let detailLength: Int
    let isEnabled: Bool
    let onChange: (String) -> Void

    var body: some View {
        let label = String(localized: "story_report_detail_label", bundle: .module)
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            Text(label)
                .manyakTextStyle(theme.typography.labelLarge)
                .foregroundStyle(theme.colors.text)
                .accessibilityHidden(true)
            VStack(alignment: .trailing, spacing: theme.spacing.inline) {
                // 자리 표시 문구도 같은 칸에 두어 큰 글자에서 여러 줄이 되어도 잘리지 않게 합니다.
                ZStack(alignment: .topLeading) {
                    if detail.isEmpty {
                        Text(String(localized: "story_report_detail_placeholder", bundle: .module))
                            .manyakTextStyle(theme.typography.bodyMedium)
                            .foregroundStyle(theme.colors.textSubtlest)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .accessibilityHidden(true)
                    }
                    DetailTextView(
                        text: detail,
                        style: theme.typography.bodyMedium,
                        textColor: theme.colors.text,
                        isEditable: isEnabled,
                        accessibilityName: label,
                        focusRequest: focusRequest,
                        isFocused: $isFocused,
                        onChange: onChange
                    )
                }
                Text(
                    String(
                        format: String(localized: "input_counter", bundle: .module),
                        detailLength,
                        StoryReportDetail.maxLength
                    )
                )
                .manyakTextStyle(theme.typography.bodySmall)
                .foregroundStyle(theme.colors.textSubtle)
            }
            .padding(.horizontal, theme.spacing.controlHorizontal)
            .padding(.vertical, theme.spacing.controlVertical)
            .background(theme.colors.surfaceRaised, in: theme.shapes.control)
            .overlay {
                theme.shapes.control.strokeBorder(
                    isFocused ? theme.colors.borderInput : theme.colors.border,
                    lineWidth: theme.sizes.inputBorderWidth
                )
            }
            .contentShape(theme.shapes.control)
            // 한 줄 높이의 입력창 바깥 여백을 눌러도 입력을 시작합니다.
            .onTapGesture {
                if isEnabled { focusRequest += 1 }
            }
        }
    }
}

/// 조합 상태(marked text)를 읽으려고 UIKit 입력창을 씁니다. SwiftUI 입력창은 조합 여부를 알려 주지 않습니다.
struct DetailTextView: UIViewRepresentable {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let text: String
    let style: ManyakTextStyle
    let textColor: Color
    let isEditable: Bool
    let accessibilityName: String
    let focusRequest: Int
    @Binding var isFocused: Bool
    let onChange: (String) -> Void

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
        textView.tintColor = UIColor(textColor)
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
        if isEditable, focusRequest != context.coordinator.lastFocusRequest {
            context.coordinator.lastFocusRequest = focusRequest
            textView.becomeFirstResponder()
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
            textView.isEditable = isEditable
        }
        textView.accessibilityTraits = isEditable ? [] : .notEnabled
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
            .foregroundColor: UIColor(textColor),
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
        var parent: DetailTextView?
        var lastFocusRequest = 0
        var appliedMetrics: ManyakTextStyle.Metrics?
        var attributes: [NSAttributedString.Key: Any] = [:]
        /// 보냈지만 상태에 아직 반영되지 않은 값입니다. 보낸 순서대로 둡니다.
        private var unacknowledged: [String] = []
        /// 상태에서 마지막으로 확인한 상세입니다.
        var acknowledged = ""
        /// 상태에 이미 있는 값은 다시 보내지 않습니다.
        var lastSent: String?
        private var isTrimScheduled = false

        /// 상태의 상세를 받습니다. 입력창이 보낸 값이 늦게 돌아온 것이거나 이미 확인한 값이 다시 그려진 것이면
        /// 입력창을 그대로 두고, 그 밖의 값(입력창 밖에서 바뀐 상세)은 조합 중이 아닐 때만 입력창에 씁니다.
        func receive(_ detail: String, in textView: UITextView) {
            if let index = unacknowledged.firstIndex(where: { StoryReportDetail.limited($0) == detail }) {
                unacknowledged.removeFirst(index + 1)
                acknowledged = detail
                return
            }
            guard detail != acknowledged, textView.markedTextRange == nil else { return }
            acknowledged = detail
            unacknowledged.removeAll()
            lastSent = detail
            guard detail != textView.text else { return }
            let cursor = min(textView.selectedRange.location, (detail as NSString).length)
            textView.attributedText = NSAttributedString(string: detail, attributes: attributes)
            textView.selectedRange = NSRange(location: cursor, length: 0)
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
                let limited = StoryReportDetail.limited(textView.text)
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
            let expected = StoryReportDetail.limited(text)
            if expected != StoryReportDetail.limited(unacknowledged.last ?? acknowledged) {
                unacknowledged.append(text)
            }
            parent?.onChange(text)
        }
    }
}
