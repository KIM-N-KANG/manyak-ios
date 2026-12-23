import Testing

@testable import ManyakCommon

@Suite("오류 종류")
struct DomainErrorTests {
    @Test("차단한 작성자의 404만 없는 스토리와 구분한다")
    func authorBlocked() {
        #expect(DomainError.server(status: 404, code: "AUTHOR_BLOCKED", requestId: nil).isAuthorBlocked)
        #expect(!DomainError.server(status: 404, code: "NOT_FOUND", requestId: nil).isAuthorBlocked)
        #expect(!DomainError.server(status: 404, code: nil, requestId: nil).isAuthorBlocked)
        #expect(!DomainError.network.isAuthorBlocked)
    }
}
