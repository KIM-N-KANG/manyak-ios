import Foundation
import Synchronization

/// `URLSession` 요청을 `URLProtocol`로 가로채 테스트가 정한 응답을 돌려주는 대역입니다.
///
/// 대역마다 세션 구성이 다르므로 여러 테스트가 동시에 돌아도 서로의 요청을 받지 않습니다.
/// 응답을 늦추려면 처리기 안에서 기다리면 되고, 요청이 취소되면 처리기 작업도 취소됩니다.
public final class HTTPStub: Sendable {
    public typealias Handler = @Sendable (URLRequest) async throws -> Response

    public struct Response: Sendable {
        public var status: Int
        public var headers: [String: String]
        public var body: Data
        /// 응답 머리 뒤 `body`에 이어 흘려 보낼 조각입니다. 스트림이 끝나야 응답이 끝납니다.
        /// 끝내지 않고 두면 연결이 열린 채 다음 바이트를 기다리는 서버를 흉내 냅니다.
        /// 스트림은 한 번만 읽을 수 있으므로 요청 하나의 응답에만 씁니다.
        public var chunks: AsyncStream<Data>?

        public init(
            status: Int = 200,
            headers: [String: String] = [:],
            body: Data = Data(),
            chunks: AsyncStream<Data>? = nil
        ) {
            self.status = status
            self.headers = headers
            self.body = body
            self.chunks = chunks
        }

        public static func json(_ text: String, status: Int = 200, headers: [String: String] = [:]) -> Response {
            Response(
                status: status,
                headers: headers.merging(["Content-Type": "application/json"]) { own, _ in own },
                body: Data(text.utf8)
            )
        }
    }

    static let routeHeader = "X-Manyak-Stub-Route"

    public let session: URLSession
    private let id = UUID().uuidString
    private let route: StubRoute

    public init(handler: @escaping Handler) {
        route = StubRoute(handler: handler)
        session = URLSession(configuration: Self.configuration(routeID: id))
        StubRoute.register(route, for: id)
    }

    deinit {
        session.invalidateAndCancel()
        StubRoute.unregister(id)
    }

    /// 요청 계층이 세션을 직접 만들 때 넘길 구성입니다. 이 대역의 처리기로 요청이 갑니다.
    public func makeConfiguration() -> URLSessionConfiguration {
        Self.configuration(routeID: id)
    }

    /// 받은 순서대로의 요청입니다. 본문은 `httpBody`에 담고 대역의 경로 헤더는 뺍니다.
    public var requests: [URLRequest] {
        route.requests.withLock { $0 }
    }

    private static func configuration(routeID: String) -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        configuration.httpAdditionalHeaders = [routeHeader: routeID]
        return configuration
    }
}

final class StubRoute: Sendable {
    // URLSession은 프로토콜 객체를 클래스로만 만들어 인스턴스에 처리기를 넘길 수 없으므로 경로 헤더로 찾습니다.
    private static let routes = Mutex<[String: StubRoute]>([:])

    let handler: HTTPStub.Handler
    let requests = Mutex<[URLRequest]>([])

    init(handler: @escaping HTTPStub.Handler) {
        self.handler = handler
    }

    static func register(_ route: StubRoute, for id: String) {
        routes.withLock { $0[id] = route }
    }

    static func unregister(_ id: String) {
        _ = routes.withLock { $0.removeValue(forKey: id) }
    }

    static func route(for id: String) -> StubRoute? {
        routes.withLock { $0[id] }
    }
}

// URLProtocol은 Sendable이 아니지만 URLSession이 한 요청의 객체를 차례로만 부르고,
// 이 클래스가 바꾸는 상태는 Mutex로 감싼 응답 작업 하나뿐입니다.
final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    private let responding = Mutex<Task<Void, Never>?>(nil)

    override static func canInit(with request: URLRequest) -> Bool {
        true
    }

    override static func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard
            let id = request.value(forHTTPHeaderField: HTTPStub.routeHeader),
            let route = StubRoute.route(for: id),
            let url = request.url
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        let recorded = Self.recorded(request)
        route.requests.withLock { $0.append(recorded) }
        let task = Task {
            do {
                let response = try await route.handler(recorded)
                try Task.checkCancellation()
                guard
                    let http = HTTPURLResponse(
                        url: url,
                        statusCode: response.status,
                        httpVersion: "HTTP/1.1",
                        headerFields: response.headers
                    )
                else {
                    throw URLError(.badServerResponse)
                }
                client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: response.body)
                if let chunks = response.chunks {
                    for await chunk in chunks {
                        try Task.checkCancellation()
                        client?.urlProtocol(self, didLoad: chunk)
                    }
                    try Task.checkCancellation()
                }
                client?.urlProtocolDidFinishLoading(self)
            } catch  where Task.isCancelled {
                // stopLoading이 응답 작업을 취소했으면 URLSession이 이미 호출자에게 취소를 알렸습니다.
            } catch {
                client?.urlProtocol(self, didFailWithError: error)
            }
        }
        responding.withLock { $0 = task }
    }

    override func stopLoading() {
        responding.withLock { $0?.cancel() }
    }

    /// URLSession은 본문을 `httpBodyStream`으로 넘기므로 테스트가 읽기 쉽게 `httpBody`로 옮깁니다.
    private static func recorded(_ request: URLRequest) -> URLRequest {
        var recorded = request
        recorded.setValue(nil, forHTTPHeaderField: HTTPStub.routeHeader)
        if recorded.httpBody == nil, let stream = request.httpBodyStream {
            recorded.httpBodyStream = nil
            recorded.httpBody = Data(reading: stream)
        }
        return recorded
    }
}

extension Data {
    fileprivate init(reading stream: InputStream) {
        self.init()
        stream.open()
        defer { stream.close() }
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            append(buffer, count: count)
        }
    }
}
