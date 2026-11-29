import ManyakDesignSystem
import ManyakTesting
import SwiftUI
import Testing
import UIKit

@testable import ManyakReport

@MainActor
@Suite("신고 상세 입력창과 상태 동기화")
struct StoryReportDetailFieldTests {
    private final class Sent {
        var values: [String] = []
    }

    private let sent = Sent()
    private let textView = UITextView()
    private let coordinator: DetailTextView.Coordinator

    init() {
        coordinator = DetailTextView.Coordinator()
        let sent = sent
        coordinator.parent = DetailTextView(
            text: "",
            style: ManyakTheme.standard.typography.bodyMedium,
            textColor: ManyakTheme.standard.colors.text,
            isEditable: true,
            accessibilityName: "",
            focusRequest: 0,
            isFocused: .constant(false)
        ) { sent.values.append($0) }
        coordinator.lastSent = ""
        textView.delegate = coordinator
    }

    private func type(_ text: String) {
        textView.text = text
        coordinator.textViewDidChange(textView)
    }

    /// 499 단위입니다. 한글 한 글자를 더하면 500, 두 글자를 더하면 501입니다.
    private let nearLimit = String(repeating: "가", count: 499)

    @Test("보낸 값이 늦게 돌아와도 입력창의 앞선 글자를 되돌리지 않는다")
    func ignoresLateEchoes() {
        type("가")
        type("가나")
        coordinator.receive("가", in: textView)
        #expect(textView.text == "가나")
        coordinator.receive("가나", in: textView)

        #expect(textView.text == "가나")
        #expect(sent.values == ["가", "가나"])
    }

    @Test("이미 확인한 값이 다시 그려져도 입력창의 앞선 글자를 되돌리지 않는다")
    func ignoresRedrawOfAcknowledgedValue() {
        type("가")
        coordinator.receive("가", in: textView)
        type("가나")
        coordinator.receive("가", in: textView)

        #expect(textView.text == "가나")
    }

    @Test("입력창 밖에서 바뀐 상세는 입력창에 쓴다")
    func writesExternalChange() {
        type("가")
        coordinator.receive("가", in: textView)
        coordinator.receive("다른 상세", in: textView)

        #expect(textView.text == "다른 상세")
    }

    @Test("넘친 입력은 키 처리가 끝난 뒤 잘라서 다시 보낸다")
    func trimsOverflowAfterKeyHandling() async {
        type(nearLimit + "나다")
        #expect(textView.text == nearLimit + "나다")

        #expect(await waitUntil { textView.text == nearLimit + "나" })
        #expect(sent.values == [nearLimit + "나다", nearLimit + "나"])
    }

    @Test("조합 중에는 넘쳐도 자르지 않고 상태 값으로 덮어쓰지 않으며 조합이 끝나면 자른다")
    func keepsCompositionIntact() async throws {
        type(nearLimit + "나")
        textView.selectedRange = NSRange(location: 500, length: 0)
        textView.setMarkedText("ㄷ", selectedRange: NSRange(location: 1, length: 0))
        try #require(textView.markedTextRange != nil)
        coordinator.textViewDidChange(textView)
        try await Task.sleep(for: .milliseconds(20))

        #expect(textView.text == nearLimit + "나ㄷ")
        coordinator.receive("바깥 값", in: textView)
        #expect(textView.text == nearLimit + "나ㄷ")

        textView.unmarkText()
        coordinator.textViewDidChange(textView)
        #expect(await waitUntil { textView.text == nearLimit + "나" })
        #expect(sent.values.last == nearLimit + "나")
    }
}
