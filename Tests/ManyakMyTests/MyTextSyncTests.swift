import CoreGraphics
import SwiftUI
import Testing

@testable import ManyakMy

@Suite("입력창과 상태 값 맞추기")
struct MyTextSyncTests {
    @Test("보낸 값이 늦게 돌아와도 입력창의 글자를 되돌리지 않는다")
    func keepsDraftWhenOwnValueReturnsLate() {
        var sync = MyTextSync()
        let result1 = sync.shouldSend("ㅇ", current: "")
        #expect(result1)
        let result2 = sync.shouldSend("유", current: "")
        #expect(result2)
        let result3 = sync.shouldSend("윤", current: "")
        #expect(result3)

        // 조합 중인 "윤해"가 입력창에 있는 동안 앞서 보낸 값이 차례로 돌아옵니다.
        let result4 = sync.receive("ㅇ", displayed: "윤해")
        #expect(result4 == nil)
        let result5 = sync.receive("윤", displayed: "윤해")
        #expect(result5 == nil)
    }

    @Test("입력창 밖에서 바뀐 값은 입력창에 쓴다")
    func writesExternalValue() {
        var sync = MyTextSync()
        let result6 = sync.shouldSend("AB3XK9QZ", current: "")
        #expect(result6)
        let result7 = sync.receive("AB3XK9QZ", displayed: "AB3XK9QZ")
        #expect(result7 == nil)

        // 등록에 성공하면 상태가 코드를 비웁니다.
        let result8 = sync.receive("", displayed: "AB3XK9QZ")
        #expect(result8 == "")
    }

    @Test("상태나 마지막으로 보낸 값과 같은 값은 보내지 않는다")
    func skipsUnchangedValue() {
        var sync = MyTextSync()
        let result9 = sync.shouldSend("", current: "")
        #expect(!result9)
        let result10 = sync.shouldSend("가", current: "")
        #expect(result10)
        let result11 = sync.shouldSend("가", current: "")
        #expect(!result11)
    }

    @Test("썼다 지운 값이 한 번에 반영돼도 보낸 기록이 남지 않는다")
    func clearsPendingWhenLaterValueReturns() {
        var sync = MyTextSync()
        let result12 = sync.shouldSend("가", current: "")
        #expect(result12)
        let result13 = sync.shouldSend("", current: "")
        #expect(result13)

        // 화면이 중간 값 없이 마지막 값만 그리면 그 값까지의 기록을 함께 지웁니다.
        let result14 = sync.receive("", displayed: "")
        #expect(result14 == nil)
        let result15 = sync.receive("가", displayed: "")
        #expect(result15 == "가")
    }

    @Test("상한을 넘긴 한글은 글자를 쪼개지 않고 상한에서 멈춘다")
    func limitsKoreanWithoutSplitting() {
        // 조합으로 받침이 다음 글자로 넘어가 상한을 넘으면 넘친 글자만 빠집니다.
        let name = PersonaFormStore.limitedName(String(repeating: "가", count: 19) + "하나")
        #expect(name == String(repeating: "가", count: 19) + "하")
        #expect(
            NicknameRule.limited(String(repeating: "가", count: 19) + "한글") == String(repeating: "가", count: 19) + "한"
        )
        #expect(FeedbackStore.limitedBody(String(repeating: "가", count: 499) + "나다").utf16.count == 500)
    }
}

@MainActor
@Suite("폼 칸 보이기 판정")
struct MyFormLayoutTests {
    private func layout(field: CGRect) -> MyFormLayout {
        let layout = MyFormLayout()
        layout.scrollFrame = MyFormLayout.Viewport(top: 100, bottom: 500)
        layout.fieldFrames["field"] = field
        return layout
    }

    @Test("이미 보이는 칸은 스크롤하지 않는다")
    func keepsVisibleField() {
        let layout = layout(field: CGRect(x: 0, y: 200, width: 300, height: 80))
        #expect(layout.anchorToReveal("field", whileTyping: false) == nil)
    }

    @Test("아래로 가린 칸은 아래에, 위로 가린 칸은 위에 맞춘다")
    func alignsHiddenEdge() {
        #expect(
            layout(field: CGRect(x: 0, y: 450, width: 300, height: 80)).anchorToReveal("field", whileTyping: false)
                == .bottom
        )
        #expect(
            layout(field: CGRect(x: 0, y: 60, width: 300, height: 80)).anchorToReveal("field", whileTyping: false)
                == .top
        )
    }

    @Test("보이는 범위보다 큰 칸은 누를 때 위에, 입력 중에는 아래에 맞춘다")
    func alignsTallField() {
        let layout = layout(field: CGRect(x: 0, y: 150, width: 300, height: 600))
        #expect(layout.anchorToReveal("field", whileTyping: false) == .top)
        #expect(layout.anchorToReveal("field", whileTyping: true) == .bottom)
    }

    @Test("위치를 모르면 스크롤하지 않는다")
    func skipsUnknownField() {
        #expect(MyFormLayout().anchorToReveal("field", whileTyping: false) == nil)
    }

    @Test("키보드가 하단 막대보다 올라오면 키보드 위 끝까지만 보이고 그 높이만큼 스크롤 여백을 둔다")
    func keyboardCoversFixedBar() {
        let layout = layout(field: CGRect(x: 0, y: 380, width: 300, height: 80))
        layout.keyboardTop = 560
        #expect(layout.viewport?.bottom == 500)
        #expect(layout.keyboardOverlap == 0)

        layout.keyboardTop = 420
        #expect(layout.viewport?.bottom == 420)
        #expect(layout.keyboardOverlap == 80)
        #expect(layout.anchorToReveal("field", whileTyping: false) == .bottom)
    }

    @Test("여러 줄 칸의 키보드 위 완료 막대 높이만큼 더 올려 보인다")
    func reservesKeyboardBar() {
        let layout = layout(field: CGRect(x: 0, y: 300, width: 300, height: 80))
        layout.keyboardTop = 420
        #expect(layout.anchorToReveal("field", whileTyping: false) == nil)

        layout.keyboardBarHeight = 56
        #expect(layout.viewport?.bottom == 364)
        #expect(layout.keyboardOverlap == 136)
        #expect(layout.anchorToReveal("field", whileTyping: false) == .bottom)
    }
}
