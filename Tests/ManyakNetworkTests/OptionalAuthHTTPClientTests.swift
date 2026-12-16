import Foundation
import ManyakCommon
import ManyakNetwork
import ManyakTesting
import Testing

@Suite("게스트도 받는 요청의 클라이언트")
struct OptionalAuthHTTPClientTests {
    private func makeOptionalAuth(
        _ stub: HTTPStub,
        tokens: FakeAccessTokenProvider = FakeAccessTokenProvider(),
        isGuest: Bool
    ) -> OptionalAuthHTTPClient {
        let client = makeClient(stub)
        return OptionalAuthHTTPClient(
            client: client,
            authorized: AuthorizedHTTPClient(client: client, tokens: tokens),
            isGuest: { isGuest }
        )
    }

    @Test("게스트는 토큰 없이, 회원은 토큰과 함께 보낸다", arguments: [(true, nil), (false, "Bearer access-1")])
    func authorization(isGuest: Bool, expected: String?) async throws {
        let stub = HTTPStub { _ in .json(#"{"id":"a","createdAt":"2026-11-29T01:02:03Z"}"#) }
        let client = makeOptionalAuth(stub, isGuest: isGuest)

        #expect(try await client.send(HTTPRequest(.get, "stories/a"), decoding: Item.self).get().id == "a")
        try await client.send(HTTPRequest(.post, "feedbacks")).get()

        #expect(stub.requests.map { $0.value(forHTTPHeaderField: "Authorization") } == [expected, expected])
    }

    @Test("회원의 토큰을 얻지 못하면 익명으로 보내지 않고 그 실패를 돌려준다")
    func memberWithoutTokenIsNotAnonymous() async throws {
        let stub = HTTPStub { _ in .init(status: 204) }
        let tokens = FakeAccessTokenProvider(current: .failure(.network))

        let result = try await makeOptionalAuth(stub, tokens: tokens, isGuest: false).send(
            HTTPRequest(.get, "stories/a")
        )

        #expect(result.failure == .network)
        #expect(stub.requests.isEmpty)
    }

    @Test("회원의 재발급이 거절되면 익명으로 다시 보내지 않는다")
    func rejectedRefreshIsNotAnonymous() async throws {
        let stub = HTTPStub { _ in .init(status: 401) }
        let tokens = FakeAccessTokenProvider(afterUnauthorized: .failure(.unauthorized))

        let result = try await makeOptionalAuth(stub, tokens: tokens, isGuest: false).send(
            HTTPRequest(.get, "stories/a")
        )

        #expect(result.failure == .unauthorized)
        #expect(stub.requests.map { $0.value(forHTTPHeaderField: "Authorization") } == ["Bearer access-1"])
    }
}
