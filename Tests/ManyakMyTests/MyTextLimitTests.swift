import Testing

@testable import ManyakMy

@Suite("마이 입력 상한")
struct MyTextLimitTests {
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
