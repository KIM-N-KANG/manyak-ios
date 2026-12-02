import Foundation
import ManyakCommon
import ManyakNetwork
import ManyakTesting
import Testing

@Suite("요청 계층의 공통 헤더와 요청 구성")
struct HTTPClientHeaderTests {
    @Test("모든 요청에 기기 ID, 세션 ID, 플랫폼과 앱 버전을 싣고 request ID와 토큰은 싣지 않는다")
    func addsCommonHeaders() async throws {
        let stub = HTTPStub { _ in .init(status: 204) }

        let result = try await makeClient(stub).send(
            HTTPRequest(.post, "auth/logout", headers: ["X-Manyak-Request-Id": "made-by-client"])
        )

        #expect(throws: Never.self) { try result.get() }
        let request = try #require(stub.requests.first)
        #expect(request.value(forHTTPHeaderField: "X-Manyak-Device-Id") == "device-1")
        #expect(request.value(forHTTPHeaderField: "X-Manyak-Session-Id") == "1764000000000")
        #expect(request.value(forHTTPHeaderField: "X-Manyak-Platform") == "ios")
        #expect(request.value(forHTTPHeaderField: "X-Manyak-App-Version") == "1.0.0")
        #expect(request.value(forHTTPHeaderField: "X-Manyak-Request-Id") == nil)
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(request.value(forHTTPHeaderField: "Accept") == "application/json")
    }

    @Test("세션 ID가 없거나 음수이면 세션 헤더를 싣지 않는다", arguments: [nil, -1] as [Int64?])
    func omitsMissingSessionId(sessionId: Int64?) async throws {
        let stub = HTTPStub { _ in .init(status: 204) }

        _ = try await makeClient(stub, sessionIds: FakeSessionIds(value: sessionId)).send(HTTPRequest(.get, "ping"))

        let request = try #require(stub.requests.first)
        #expect(request.value(forHTTPHeaderField: "X-Manyak-Session-Id") == nil)
    }

    @Test("기기 ID를 준비하지 못하면 요청을 보내지 않고 네트워크 실패로 돌려준다")
    func blocksRequestWithoutDeviceId() async throws {
        let stub = HTTPStub { _ in .init(status: 204) }

        let result = try await makeClient(stub, deviceIds: FakeDeviceIds(value: nil)).send(HTTPRequest(.get, "ping"))

        #expect(result.failure == .network)
        #expect(stub.requests.isEmpty)
    }

    @Test("경로, 쿼리와 JSON 본문을 기준 주소 위에 구성한다")
    func buildsURLAndBody() async throws {
        let stub = HTTPStub { _ in .init(status: 204) }
        let createdAt = try Date("2026-11-29T01:02:03.500Z", strategy: .iso8601)

        _ = try await makeClient(stub).send(
            HTTPRequest(
                .post,
                "stories/abc/chats",
                query: [URLQueryItem(name: "q", value: "a+b 한글"), URLQueryItem(name: "page", value: "2")],
                headers: ["X-Manyak-Consent-Token": "consent-1"],
                body: Item(id: "x", createdAt: createdAt)
            )
        )

        let request = try #require(stub.requests.first)
        #expect(request.httpMethod == "POST")
        #expect(
            request.url?.absoluteString
                == "https://dev-api.manyak.app/api/v1/stories/abc/chats?q=a%2Bb%20%ED%95%9C%EA%B8%80&page=2"
        )
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(request.value(forHTTPHeaderField: "X-Manyak-Consent-Token") == "consent-1")
        let body = try #require(request.httpBody)
        let sent = try ServerJSON.makeDecoder().decode(Item.self, from: body)
        #expect(sent == Item(id: "x", createdAt: createdAt))
    }

    @Test("요청별 한도가 있으면 그 시간까지 응답을 기다리고 없으면 세션 기본값을 쓴다")
    func appliesRequestTimeout() async throws {
        let stub = HTTPStub { _ in .init(status: 204) }
        let client = makeClient(stub)

        _ = try await client.send(HTTPRequest(.post, "stories/simple/storylines", timeout: .seconds(120)))
        _ = try await client.send(HTTPRequest(.get, "auth/me"))

        let timeouts = stub.requests.map(\.timeoutInterval)
        #expect(timeouts.first == 120)
        #expect(timeouts.last != 120)
    }

    @Test("Info.plist에서 기준 주소와 마케팅 버전을 읽는다")
    func readsConfigurationFromInfoDictionary() throws {
        let configuration = try #require(
            HTTPConfiguration(infoDictionary: [
                "ManyakBaseURL": "https://dev-api.manyak.app/api/v1/",
                "CFBundleShortVersionString": "1.0.0",
            ])
        )

        #expect(configuration.baseURL.absoluteString == "https://dev-api.manyak.app/api/v1/")
        #expect(configuration.appVersion == "1.0.0")
        #expect(HTTPConfiguration(infoDictionary: ["ManyakBaseURL": "", "CFBundleShortVersionString": "1.0.0"]) == nil)
        #expect(HTTPConfiguration(infoDictionary: ["ManyakBaseURL": "https://dev-api.manyak.app/api/v1/"]) == nil)
    }
}

@Suite("상태별 기본 변환과 request ID 보관")
struct HTTPClientStatusTests {
    @Test("성공 본문을 해석하고 알 수 없는 필드는 무시한다")
    func decodesSuccess() async throws {
        let stub = HTTPStub { _ in
            .json(#"{"id":"a","createdAt":"2026-11-29T01:02:03Z","extra":1}"#)
        }

        let result = try await makeClient(stub).send(HTTPRequest(.get, "items/a"), decoding: Item.self)

        #expect(try result.get() == Item(id: "a", createdAt: try Date("2026-11-29T01:02:03Z", strategy: .iso8601)))
    }

    @Test(
        "본문이 필요한 성공에 본문이 없거나 형식이 다르면 serialization이다",
        arguments: ["", "not json", #"{"id":"a"}"#, #"{"id":"a","createdAt":"yesterday"}"#]
    )
    func failsToDecode(body: String) async throws {
        let stub = HTTPStub { _ in .json(body) }

        let result = try await makeClient(stub).send(HTTPRequest(.get, "items/a"), decoding: Item.self)

        #expect(result.failure == .serialization)
    }

    @Test("본문 없는 성공은 본문을 해석하지 않고 성공이다", arguments: [200, 204])
    func noContentSucceeds(status: Int) async throws {
        let stub = HTTPStub { _ in .init(status: status, body: Data("ignored".utf8)) }

        let result = try await makeClient(stub).send(HTTPRequest(.delete, "items/a"))

        #expect(throws: Never.self) { try result.get() }
    }

    @Test(
        "오류 상태를 기본 변환표대로 바꾸고 서버 오류에 응답 request ID와 오류 코드를 담는다",
        arguments: [
            (401, #"{"code":"TOKEN_EXPIRED"}"#, DomainError.unauthorized),
            (403, #"{"code":"ACCOUNT_SUSPENDED"}"#, .accountSuspended),
            (
                404, #"{"status":404,"code":"STORY_NOT_FOUND","message":"x","path":"/x","details":[]}"#,
                .server(status: 404, code: "STORY_NOT_FOUND", requestId: "req-1")
            ),
            (500, "<html>bad gateway</html>", .server(status: 500, code: nil, requestId: "req-1")),
        ]
    )
    func mapsErrorStatus(status: Int, body: String, expected: DomainError) async throws {
        let stub = HTTPStub { _ in .json(body, status: status, headers: ["X-Manyak-Request-Id": "req-1"]) }

        let decoded = try await makeClient(stub).send(HTTPRequest(.get, "items/a"), decoding: Item.self)
        let empty = try await makeClient(stub).send(HTTPRequest(.delete, "items/a"))

        #expect(decoded.failure == expected)
        #expect(empty.failure == expected)
    }

    @Test("요청이 기본 변환을 바꿀 수 있다")
    func requestOverridesMapping() async throws {
        let stub = HTTPStub { _ in .json(#"{"code":"FORBIDDEN"}"#, status: 403) }
        let request = HTTPRequest(.patch, "personas/a") { response in
            .server(status: response.status, code: response.code, requestId: response.requestId)
        }

        let result = try await makeClient(stub).send(request)

        #expect(result.failure == .server(status: 403, code: "FORBIDDEN", requestId: nil))
    }

    @Test("연결 실패와 시간 초과는 network이다", arguments: [URLError.Code.notConnectedToInternet, .timedOut])
    func mapsURLErrorToNetwork(code: URLError.Code) async throws {
        let stub = HTTPStub { _ in throw URLError(code) }

        let result = try await makeClient(stub).send(HTTPRequest(.get, "ping"))

        #expect(result.failure == .network)
    }
}

@Suite("요청 취소")
struct HTTPClientCancellationTests {
    @Test("응답 전에 작업이 취소되면 실패로 바꾸지 않고 CancellationError를 던지며 전송도 취소한다")
    func propagatesCancellation() async throws {
        let handlerCancelled = Flag()
        let stub = HTTPStub { _ in
            do {
                try await Task.sleep(for: .seconds(60))
            } catch {
                handlerCancelled.set()
                throw error
            }
            return .init(status: 204)
        }
        let client = makeClient(stub)
        let task = Task { try await client.send(HTTPRequest(.get, "slow")) }
        #expect(await waitUntil { stub.requests.count == 1 })

        task.cancel()

        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(await waitUntil { handlerCancelled.isSet })
    }
}

extension Result {
    var failure: Failure? {
        if case .failure(let error) = self { return error }
        return nil
    }
}
