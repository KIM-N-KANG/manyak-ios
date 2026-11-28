import Foundation
import ManyakTesting
import Testing

@Suite("HTTPStub")
struct HTTPStubTests {
    @Test("요청을 받은 그대로 기록하고 정한 응답을 돌려준다")
    func recordsRequestAndResponds() async throws {
        let stub = HTTPStub { _ in
            .json(#"{"ok":true}"#, status: 201, headers: ["X-Manyak-Request-Id": "req-1"])
        }
        var request = URLRequest(url: try #require(URL(string: "https://dev-api.manyak.app/api/v1/items?page=2")))
        request.httpMethod = "POST"
        request.httpBody = Data("hello".utf8)
        request.setValue("device-1", forHTTPHeaderField: "X-Manyak-Device-Id")

        let (data, response) = try await stub.session.data(for: request)

        let http = try #require(response as? HTTPURLResponse)
        #expect(http.statusCode == 201)
        #expect(http.value(forHTTPHeaderField: "X-Manyak-Request-Id") == "req-1")
        #expect(String(bytes: data, encoding: .utf8) == #"{"ok":true}"#)
        let recorded = try #require(stub.requests.first)
        #expect(stub.requests.count == 1)
        #expect(recorded.httpMethod == "POST")
        #expect(recorded.url?.absoluteString == "https://dev-api.manyak.app/api/v1/items?page=2")
        #expect(recorded.value(forHTTPHeaderField: "X-Manyak-Device-Id") == "device-1")
        #expect(recorded.httpBody == Data("hello".utf8))
        #expect(recorded.value(forHTTPHeaderField: "X-Manyak-Stub-Route") == nil)
    }

    @Test("처리기가 던진 URLError를 호출자가 받는다")
    func propagatesURLError() async throws {
        let stub = HTTPStub { _ in throw URLError(.notConnectedToInternet) }
        let url = try #require(URL(string: "https://dev-api.manyak.app/api/v1/ping"))

        let error = await #expect(throws: URLError.self) {
            try await stub.session.data(from: url)
        }

        #expect(error?.code == .notConnectedToInternet)
    }

    @Test("응답 전에 요청 작업이 취소되면 호출자는 URLError 취소를 받는다")
    func cancellationReachesCaller() async throws {
        let stub = HTTPStub { _ in
            try await Task.sleep(for: .seconds(60))
            return .init()
        }
        let url = try #require(URL(string: "https://dev-api.manyak.app/api/v1/slow"))
        let request = Task { try await stub.session.data(from: url) }
        #expect(await waitUntil { stub.requests.count == 1 })

        request.cancel()

        let error = await #expect(throws: URLError.self) {
            try await request.value
        }
        #expect(error?.code == .cancelled)
    }

    @Test("동시에 쓰는 대역끼리 서로의 요청을 받지 않는다")
    func stubsAreIsolated() async throws {
        let first = HTTPStub { _ in .init(status: 200) }
        let second = HTTPStub { _ in .init(status: 404) }
        let url = try #require(URL(string: "https://dev-api.manyak.app/api/v1/a"))

        async let firstResponse = first.session.data(from: url)
        async let secondResponse = second.session.data(from: url)
        let statuses = try await [firstResponse.1, secondResponse.1].map { ($0 as? HTTPURLResponse)?.statusCode }

        #expect(statuses == [200, 404])
        #expect(first.requests.count == 1)
        #expect(second.requests.count == 1)
    }

    @Test("구성으로 만든 세션의 요청도 같은 처리기로 간다")
    func configurationRoutesToHandler() async throws {
        let stub = HTTPStub { _ in .init(status: 204) }
        let session = URLSession(configuration: stub.makeConfiguration())
        let url = try #require(URL(string: "https://dev-api.manyak.app/api/v1/b"))

        let (_, response) = try await session.data(from: url)

        #expect((response as? HTTPURLResponse)?.statusCode == 204)
        #expect(stub.requests.count == 1)
    }
}
