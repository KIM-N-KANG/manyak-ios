import ManyakCommon

/// 피드백 화면이 보내는 요청입니다. 앱은 `FeedbackAPI`를 넘기고 테스트는 대역을 넘깁니다.
protocol FeedbackSending: Sendable {
    func send(body: String, email: String?) async throws(CancellationError) -> DomainResult<Void>
}

/// 피드백 입력 규칙입니다. 글자 수는 서버처럼 UTF-16 단위로 셉니다.
enum FeedbackRule {
    static let bodyMaxLength = 500
    static let emailMaxLength = 320

    /// 앞뒤 공백을 뺀 값이 비었거나 `@`와 점이 있는 형식이면 받습니다.
    static func isValidEmail(_ email: String) -> Bool {
        email.isEmpty || email.wholeMatch(of: /[^\s@]+@[^\s@]+\.[^\s@]+/) != nil
    }

    /// 상한 안에서 글자를 쪼개지 않고 자릅니다.
    static func prefix(_ text: String, units limit: Int) -> String {
        var used = 0
        var result = ""
        for character in text {
            used += character.utf16.count
            guard used <= limit else { break }
            result.append(character)
        }
        return result
    }
}
