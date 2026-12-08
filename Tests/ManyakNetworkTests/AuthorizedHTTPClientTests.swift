import Foundation
import ManyakCommon
import ManyakNetwork
import ManyakTesting
import Testing

@Suite("인증 클라이언트의 토큰과 401 뒤 재전송")
struct AuthorizedHTTPClientTests {
    private func authorized(_ stub: HTTPStub, tokens: FakeAccessTokenProvider) -> AuthorizedHTTPClient {
        AuthorizedHTTPClient(client: makeClient(stub), tokens: tokens)
    }

    @Test("토큰 포트의 토큰을 Bearer로 붙이고 공통 헤더도 싣는다")
    func attachesBearer() async throws {
        let stub = HTTPStub { _ in .json(#"{"id":"a","createdAt":"2026-11-29T01:02:03Z"}"#) }
        let tokens = FakeAccessTokenProvider()

        let result = try await authorized(stub, tokens: tokens).send(HTTPRequest(.get, "auth/me"), decoding: Item.self)

        #expect(try result.get().id == "a")
        let request = try #require(stub.requests.first)
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer access-1")
        #expect(request.value(forHTTPHeaderField: "X-Manyak-Platform") == "ios")
        #expect(tokens.rejected.isEmpty)
    }

    @Test("성공 상태 코드를 본문과 함께 돌려준다", arguments: [200, 202])
    func returnsSuccessStatus(status: Int) async throws {
        let stub = HTTPStub { _ in .json(#"{"id":"a","createdAt":"2026-11-29T01:02:03Z"}"#, status: status) }

        let result = try await authorized(stub, tokens: FakeAccessTokenProvider())
            .sendWithStatus(HTTPRequest(.patch, "stories/a"), decoding: Item.self)

        let success = try result.get()
        #expect(success.status == status)
        #expect(success.body.id == "a")
    }

    @Test("토큰을 얻지 못하면 요청을 보내지 않고 그 실패를 돌려준다", arguments: [DomainError.unauthorized, .network])
    func doesNotSendWithoutToken(error: DomainError) async throws {
        let stub = HTTPStub { _ in .init(status: 204) }

        let result = try await authorized(stub, tokens: FakeAccessTokenProvider(current: .failure(error)))
            .send(HTTPRequest(.get, "auth/me"))

        #expect(result.failure == error)
        #expect(stub.requests.isEmpty)
    }

    @Test("401을 받으면 보낸 토큰을 넘겨 새 토큰을 받고 원 요청을 한 번 재전송한다")
    func retriesOnceAfterUnauthorized() async throws {
        let stub = HTTPStub { request in
            request.value(forHTTPHeaderField: "Authorization") == "Bearer access-2"
                ? .init(status: 204) : .json(#"{"code":"TOKEN_EXPIRED"}"#, status: 401)
        }
        let tokens = FakeAccessTokenProvider()

        let result = try await authorized(stub, tokens: tokens).send(HTTPRequest(.post, "chats/a/messages"))

        #expect(throws: Never.self) { try result.get() }
        #expect(tokens.rejected == [AccessToken(value: "access-1", generation: 1)])
        #expect(
            stub.requests.map { $0.value(forHTTPHeaderField: "Authorization") } == [
                "Bearer access-1", "Bearer access-2",
            ]
        )
        #expect(stub.requests.map(\.httpMethod) == ["POST", "POST"])
    }

    @Test("재전송도 401이면 다시 재발급하지 않고 unauthorized로 돌려준다")
    func secondUnauthorizedIsFinal() async throws {
        let stub = HTTPStub { _ in .json(#"{"code":"TOKEN_EXPIRED"}"#, status: 401) }
        let tokens = FakeAccessTokenProvider()

        let result = try await authorized(stub, tokens: tokens).send(HTTPRequest(.get, "auth/me"))

        #expect(result.failure == .unauthorized)
        #expect(stub.requests.count == 2)
        #expect(tokens.rejected.count == 1)
    }

    @Test(
        "401 뒤 토큰을 얻지 못하면 재전송하지 않고 원 요청이 그 실패로 끝난다",
        arguments: [DomainError.network, .unauthorized, .server(status: 503, code: nil, requestId: nil)]
    )
    func refreshFailureEndsOriginalRequest(error: DomainError) async throws {
        let stub = HTTPStub { _ in .init(status: 401) }

        let result = try await authorized(stub, tokens: FakeAccessTokenProvider(afterUnauthorized: .failure(error)))
            .send(HTTPRequest(.get, "auth/me"))

        #expect(result.failure == error)
        #expect(stub.requests.count == 1)
    }

    @Test("401 뒤 받은 토큰의 세대가 다르면 재전송하지 않고 unauthorized로 끝낸다")
    func doesNotRetryAcrossGenerations() async throws {
        let stub = HTTPStub { _ in .init(status: 401) }
        let tokens = FakeAccessTokenProvider(
            afterUnauthorized: .success(AccessToken(value: "other-member", generation: 2))
        )

        let result = try await authorized(stub, tokens: tokens).send(HTTPRequest(.post, "personas"))

        #expect(result.failure == .unauthorized)
        #expect(stub.requests.count == 1)
    }

    @Test("401이 아닌 오류 상태는 토큰을 다시 받지 않는다")
    func otherErrorsDoNotRefresh() async throws {
        let stub = HTTPStub { _ in .init(status: 403) }
        let tokens = FakeAccessTokenProvider()

        let result = try await authorized(stub, tokens: tokens).send(HTTPRequest(.get, "auth/me"))

        #expect(result.failure == .accountSuspended)
        #expect(tokens.rejected.isEmpty)
    }
}

@Suite("SSE에 쓰는 바이트 응답")
struct HTTPStreamTests {
    @Test("성공 응답의 본문을 바이트로 흘려 받고 공통 헤더를 싣는다")
    func streamsSuccessBody() async throws {
        let stub = HTTPStub { _ in
            .init(status: 200, headers: ["Content-Type": "text/event-stream"], body: Data("data: 1\n\n".utf8))
        }

        let bytes = try await makeClient(stub).stream(HTTPRequest(.get, "chats/a/stream")).get()

        var received = Data()
        for try await byte in bytes {
            received.append(byte)
        }
        #expect(String(bytes: received, encoding: .utf8) == "data: 1\n\n")
        #expect(stub.requests.first?.value(forHTTPHeaderField: "X-Manyak-Device-Id") == "device-1")
        #expect(stub.requests.first?.value(forHTTPHeaderField: "Accept") == "text/event-stream")
    }

    @Test("오류 상태는 본문의 오류 코드를 읽어 변환한다")
    func mapsStreamErrorStatus() async throws {
        let stub = HTTPStub { _ in
            .json(#"{"code":"CHAT_NOT_FOUND"}"#, status: 404, headers: ["X-Manyak-Request-Id": "req-9"])
        }

        let result = try await makeClient(stub).stream(HTTPRequest(.get, "chats/a/stream"))

        #expect(result.failure == .server(status: 404, code: "CHAT_NOT_FOUND", requestId: "req-9"))
    }

    @Test("인증 스트림도 401 뒤 한 번 재전송한다")
    func authorizedStreamRetries() async throws {
        let stub = HTTPStub { request in
            request.value(forHTTPHeaderField: "Authorization") == "Bearer access-2"
                ? .init(status: 200, body: Data("ok".utf8)) : .init(status: 401)
        }
        let client = AuthorizedHTTPClient(client: makeClient(stub), tokens: FakeAccessTokenProvider())

        let bytes = try await client.stream(HTTPRequest(.post, "chats/a/messages")).get()

        var received = Data()
        for try await byte in bytes {
            received.append(byte)
        }
        #expect(String(bytes: received, encoding: .utf8) == "ok")
        #expect(stub.requests.count == 2)
    }
}
