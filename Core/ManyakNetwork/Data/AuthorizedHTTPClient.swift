import Foundation
import ManyakCommon

/// access 토큰을 붙이는 요청 클라이언트입니다.
///
/// 토큰은 `AccessTokenProvider`에서 받고, 401을 받으면 토큰을 다시 받아 원 요청을 한 번만 재전송합니다.
/// 재발급의 직렬화와 세션 처리는 토큰 포트 구현이 맡고 이 타입은 재전송 횟수만 지킵니다.
public struct AuthorizedHTTPClient: Sendable {
    private let client: HTTPClient
    private let tokens: any AccessTokenProvider

    public init(client: HTTPClient, tokens: any AccessTokenProvider) {
        self.client = client
        self.tokens = tokens
    }

    public func send<Response: Decodable & Sendable>(
        _ request: HTTPRequest,
        decoding type: Response.Type
    ) async throws(CancellationError) -> DomainResult<Response> {
        try await exchange(request, as: Data.self).flatMap { $0.decoded(type, for: request) }
    }

    public func send(_ request: HTTPRequest) async throws(CancellationError) -> DomainResult<Void> {
        try await exchange(request, as: Data.self).flatMap { $0.noContent(for: request) }
    }

    /// 성공 상태 코드와 본문을 함께 돌려줍니다. 성공 상태마다 뜻이 다른 응답에 씁니다.
    /// 본문은 상태마다 다른 모양을 모두 받는 값으로 읽습니다.
    public func sendWithStatus<Response: Decodable & Sendable>(
        _ request: HTTPRequest,
        decoding type: Response.Type
    ) async throws(CancellationError) -> DomainResult<HTTPSuccess<Response>> {
        try await exchange(request, as: Data.self).flatMap { exchange in
            exchange.decoded(type, for: request).map { HTTPSuccess(status: exchange.response.statusCode, body: $0) }
        }
    }

    public func stream(_ request: HTTPRequest) async throws(CancellationError) -> DomainResult<URLSession.AsyncBytes> {
        switch try await exchange(request, as: URLSession.AsyncBytes.self) {
        case .success(let exchange): try await exchange.stream(for: request)
        case .failure(let error): .failure(error)
        }
    }

    private func exchange<Payload: HTTPPayload>(
        _ request: HTTPRequest,
        as payload: Payload.Type
    ) async throws(CancellationError) -> DomainResult<HTTPExchange<Payload>> {
        let token: AccessToken
        switch try await tokens.accessToken() {
        case .success(let current): token = current
        case .failure(let error): return .failure(error)
        }
        let first = try await client.exchange(request, bearer: token.value, as: payload)
        guard case .success(let rejected) = first, rejected.response.statusCode == 401 else { return first }
        rejected.payload.discard()
        switch try await tokens.accessToken(afterUnauthorized: token) {
        case .success(let retry) where retry.generation != token.generation:
            // 그 사이 로그아웃과 새 로그인이 끝났으면 이전 회원의 요청을 새 회원의 토큰으로 보내지 않습니다.
            return .failure(.unauthorized)
        case .success(let retry):
            // 재전송의 401은 다시 재발급하지 않고 기본 변환으로 돌려줍니다.
            return try await client.exchange(request, bearer: retry.value, as: payload)
        case .failure(let error):
            return .failure(error)
        }
    }
}

/// 성공 응답의 상태 코드와 본문입니다.
public struct HTTPSuccess<Body: Sendable>: Sendable {
    public let status: Int
    public let body: Body

    public init(status: Int, body: Body) {
        self.status = status
        self.body = body
    }
}
