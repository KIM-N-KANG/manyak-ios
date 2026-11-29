import Foundation
import ManyakCommon

/// 받은 응답 하나입니다. 상태 코드를 아직 해석하지 않았습니다.
struct HTTPExchange<Payload: HTTPPayload> {
    let payload: Payload
    let response: HTTPURLResponse

    var isSuccess: Bool {
        (200..<300).contains(response.statusCode)
    }

    func error(for request: HTTPRequest, body: Data) -> DomainError {
        let code = try? JSONDecoder().decode(ErrorBody.self, from: body).code
        return request.mapError(
            HTTPErrorResponse(
                status: response.statusCode,
                code: code,
                requestId: response.value(forHTTPHeaderField: HTTPHeader.requestId)
            )
        )
    }

    private struct ErrorBody: Decodable {
        let code: String?
    }
}

extension HTTPExchange where Payload == Data {
    func decoded<Response: Decodable>(_ type: Response.Type, for request: HTTPRequest) -> DomainResult<Response> {
        guard isSuccess else { return .failure(error(for: request, body: payload)) }
        do {
            return .success(try ServerJSON.makeDecoder().decode(type, from: payload))
        } catch {
            return .failure(.serialization)
        }
    }

    func noContent(for request: HTTPRequest) -> DomainResult<Void> {
        isSuccess ? .success(()) : .failure(error(for: request, body: payload))
    }
}

extension HTTPExchange where Payload == URLSession.AsyncBytes {
    func stream(for request: HTTPRequest) async -> DomainResult<URLSession.AsyncBytes> {
        guard isSuccess else { return .failure(error(for: request, body: await payload.errorBody())) }
        return .success(payload)
    }
}

/// 응답 본문을 받는 방식입니다. 한 번에 받는 `Data`와 흘려 받는 `URLSession.AsyncBytes` 두 가지입니다.
protocol HTTPPayload {
    static func load(_ request: URLRequest, from session: URLSession) async throws -> (Self, URLResponse)
    /// 오류 상태의 본문입니다. 오류 코드를 읽는 데만 씁니다.
    func errorBody() async -> Data
    /// 쓰지 않을 응답을 버립니다. 401 뒤 재전송하기 전에 부릅니다.
    func discard()
}

extension Data: HTTPPayload {
    static func load(_ request: URLRequest, from session: URLSession) async throws -> (Data, URLResponse) {
        try await session.data(for: request)
    }

    func errorBody() -> Data {
        self
    }

    func discard() {}
}

extension URLSession.AsyncBytes: HTTPPayload {
    static func load(
        _ request: URLRequest,
        from session: URLSession
    ) async throws -> (URLSession.AsyncBytes, URLResponse) {
        try await session.bytes(for: request)
    }

    func errorBody() async -> Data {
        defer { discard() }
        var body = Data()
        do {
            for try await byte in self {
                body.append(byte)
                // 오류 본문은 작습니다. 다른 응답이 와도 끝없이 읽지 않습니다.
                if body.count >= 64 * 1024 { break }
            }
        } catch {
            // 오류 코드를 읽지 못해도 상태 코드로 변환합니다.
        }
        return body
    }

    func discard() {
        task.cancel()
    }
}

extension Result {
    func asyncFlatMap<NewSuccess>(
        _ transform: (Success) async -> Result<NewSuccess, Failure>
    ) async -> Result<NewSuccess, Failure> {
        switch self {
        case .success(let value): await transform(value)
        case .failure(let error): .failure(error)
        }
    }
}
