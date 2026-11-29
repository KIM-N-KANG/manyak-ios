import ManyakCommon
import Testing

@Suite("DomainError 문구")
struct DomainErrorMessageTests {
    @Test(
        "종류마다 Android와 같은 문구를 붙인다",
        arguments: [
            (DomainError.network, "네트워크 연결을 확인해주세요"),
            (.serialization, "잠시 후 다시 시도해주세요"),
            (.server(status: 500, code: nil, requestId: "req-1"), "잠시 후 다시 시도해주세요"),
            (.server(status: 422, code: "CONTENT_REJECTED", requestId: nil), "수위가 높아 만들 수 없어요"),
            (.unauthorized, "다시 로그인해주세요"),
            (.accountSuspended, "이용이 제한된 계정이에요"),
            (.providerFailed(provider: .kakao, diagnostic: "KOE101"), "로그인에 실패했어요. 다시 시도해주세요"),
            (.providerNotConfigured(provider: .google), "이 빌드에서는 해당 로그인을 사용할 수 없어요"),
            (.unknown, "문제가 생겼어요. 다시 시도해주세요"),
        ]
    )
    func message(error: DomainError, expected: String) {
        #expect(error.userMessage == expected)
    }

    @Test("사용자가 닫은 제공자 로그인은 문구가 없다")
    func providerCancelledHasNoMessage() {
        #expect(DomainError.providerCancelled.userMessage == nil)
    }

    @Test("서버 오류 문구에 requestId를 드러내지 않는다")
    func serverMessageHidesRequestId() throws {
        let message = try #require(DomainError.server(status: 503, code: "X", requestId: "req-secret").userMessage)
        #expect(!message.contains("req-secret"))
    }
}
