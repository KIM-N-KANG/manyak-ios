import Foundation
import ManyakCommon

public enum HTTPMethod: String, Sendable {
    case get = "GET"
    case post = "POST"
    case put = "PUT"
    case patch = "PATCH"
    case delete = "DELETE"
}

/// 요청 하나의 기술입니다. 응답 해석은 보내는 함수(`send(_:decoding:)`, `send(_:)`, `stream(_:)`)가 정합니다.
/// 인증 수준은 요청 값이 아니라 어느 클라이언트로 보내는지(`HTTPClient`, `AuthorizedHTTPClient`)로 정합니다.
public struct HTTPRequest: Sendable {
    public var method: HTTPMethod
    /// 기준 주소(`.../api/v1/`) 뒤에 붙는 경로입니다. 앞에 `/`를 붙이지 않습니다. 예: `auth/me`
    public var path: String
    public var query: [URLQueryItem]
    /// 요청별 헤더입니다. 공통 헤더, `Accept`와 `Authorization`은 클라이언트가 붙이며 여기서 덮어쓸 수 없습니다.
    public var headers: [String: String]
    /// JSON으로 보낼 본문입니다.
    public var body: (any Encodable & Sendable)?
    /// 응답을 기다리는 한도입니다. 없으면 세션 구성의 기본값입니다. 서버가 오래 처리하는 요청만 늘립니다.
    public var timeout: Duration?
    /// 오류 상태의 변환입니다. 기본 변환과 다르게 해석해야 하는 요청만 바꿉니다.
    public var mapError: @Sendable (HTTPErrorResponse) -> DomainError

    public init(
        _ method: HTTPMethod,
        _ path: String,
        query: [URLQueryItem] = [],
        headers: [String: String] = [:],
        body: (any Encodable & Sendable)? = nil,
        timeout: Duration? = nil,
        mapError: @escaping @Sendable (HTTPErrorResponse) -> DomainError = \.defaultError
    ) {
        self.method = method
        self.path = path
        self.query = query
        self.headers = headers
        self.body = body
        self.timeout = timeout
        self.mapError = mapError
    }
}

/// 서버가 돌려준 오류 상태입니다.
public struct HTTPErrorResponse: Sendable, Equatable {
    public let status: Int
    /// 오류 본문 `ApiErrorResponse`의 `code`입니다. 본문을 해석하지 못하면 없습니다.
    public let code: String?
    /// 응답의 `X-Manyak-Request-Id`입니다. 서버 로그 상관용이며 사용자에게 보이지 않습니다.
    public let requestId: String?

    public init(status: Int, code: String?, requestId: String?) {
        self.status = status
        self.code = code
        self.requestId = requestId
    }

    /// 401은 인증 거절, 403은 정지 계정, 그 밖은 서버 오류입니다. 이 결과만으로 세션을 끝내지 않습니다.
    public var defaultError: DomainError {
        switch status {
        case 401: .unauthorized
        case 403: .accountSuspended
        default: .server(status: status, code: code, requestId: requestId)
        }
    }
}
