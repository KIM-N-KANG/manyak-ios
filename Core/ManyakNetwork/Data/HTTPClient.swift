import Foundation
import ManyakCommon

/// 인증이 없는 요청 클라이언트입니다. 로그인, 재발급과 토큰이 필요 없는 조회가 씁니다.
///
/// 공통 헤더, 오류 변환과 취소 전파는 이 타입 한 곳에서 처리하고 `AuthorizedHTTPClient`도 이 타입으로 보냅니다.
/// 요청 함수는 취소만 `CancellationError`로 던지고 그 밖의 실패는 `DomainResult`의 실패로 돌려줍니다.
public struct HTTPClient: Sendable {
    private let configuration: HTTPConfiguration
    private let session: URLSession
    private let deviceIds: any DeviceIdAccess
    private let sessionIds: any SessionIdAccess
    private let onUpdateRequired: @Sendable () -> Void

    /// - Parameter onUpdateRequired: 응답이 426(최소 버전보다 낮은 앱)이면 부릅니다. 인증 요청과 재발급 요청도 이 타입을
    ///   거치므로 모든 요청의 426이 여기로 모입니다. 요청 결과는 그대로 `server` 실패로 돌려줍니다.
    public init(
        configuration: HTTPConfiguration,
        session: URLSession,
        deviceIds: any DeviceIdAccess,
        sessionIds: any SessionIdAccess,
        onUpdateRequired: @escaping @Sendable () -> Void = {}
    ) {
        self.configuration = configuration
        self.session = session
        self.deviceIds = deviceIds
        self.sessionIds = sessionIds
        self.onUpdateRequired = onUpdateRequired
    }

    /// 성공 본문을 `Response`로 해석합니다. 본문이 없거나 형식이 다르면 `serialization`입니다.
    public func send<Response: Decodable & Sendable>(
        _ request: HTTPRequest,
        decoding type: Response.Type
    ) async throws(CancellationError) -> DomainResult<Response> {
        try await exchange(request, bearer: nil, as: Data.self).flatMap { $0.decoded(type, for: request) }
    }

    /// 본문 없는 성공(204 등)을 기다립니다. 성공 본문은 해석하지 않습니다.
    public func send(_ request: HTTPRequest) async throws(CancellationError) -> DomainResult<Void> {
        try await exchange(request, bearer: nil, as: Data.self).flatMap { $0.noContent(for: request) }
    }

    /// 성공 응답의 본문을 바이트로 흘려 받습니다. SSE가 쓰며 `Accept: text/event-stream`을 싣습니다.
    /// 오류 상태는 본문을 읽어 변환합니다. 끝까지 읽지 않고 멈추면 호출자가 `task.cancel()`로 연결을 닫습니다.
    public func stream(_ request: HTTPRequest) async throws(CancellationError) -> DomainResult<URLSession.AsyncBytes> {
        switch try await exchange(request, bearer: nil, as: URLSession.AsyncBytes.self) {
        case .success(let exchange): try await exchange.stream(for: request)
        case .failure(let error): .failure(error)
        }
    }

    /// 공통 헤더를 붙여 한 번 보내고 상태 코드와 관계없이 응답을 돌려줍니다.
    func exchange<Payload: HTTPPayload>(
        _ request: HTTPRequest,
        bearer: String?,
        as payload: Payload.Type
    ) async throws(CancellationError) -> DomainResult<HTTPExchange<Payload>> {
        if Task.isCancelled { throw CancellationError() }
        // 기기 ID 없이 보내면 서버가 회원 체험 잔여를 소진 상태로 시드할 수 있어 빈 값을 싣지 않고 보내지 않습니다.
        guard let deviceId = await deviceIds.deviceId() else { return .failure(.network) }
        let urlRequest: URLRequest
        switch makeURLRequest(request, accept: Payload.accept, deviceId: deviceId, bearer: bearer) {
        case .success(let made): urlRequest = made
        case .failure(let error): return .failure(error)
        }
        do {
            let (body, response) = try await Payload.load(urlRequest, from: session)
            guard let http = response as? HTTPURLResponse else { return .failure(.unknown) }
            // 서버는 426을 최소 버전 판정에만 씁니다. 흘려 받는 응답은 본문을 읽기 전이라 상태 코드로만 판정합니다.
            if http.statusCode == 426 { onUpdateRequired() }
            return .success(HTTPExchange(payload: body, response: http))
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch is CancellationError {
            throw CancellationError()
        } catch is URLError {
            // 원인 메시지에는 URL과 헤더가 섞일 수 있어 위로 올리지 않습니다.
            return .failure(.network)
        } catch {
            return .failure(.unknown)
        }
    }

    private func makeURLRequest(
        _ request: HTTPRequest,
        accept: String,
        deviceId: String,
        bearer: String?
    ) -> DomainResult<URLRequest> {
        assert(!request.path.hasPrefix("/"), "경로는 기준 주소 기준이라 /로 시작하지 않습니다.")
        guard
            var components = URLComponents(
                url: configuration.baseURL.appending(path: request.path),
                resolvingAgainstBaseURL: false
            )
        else { return .failure(.unknown) }
        if !request.query.isEmpty {
            components.percentEncodedQueryItems = request.query.map(Self.percentEncoded)
        }
        guard let url = components.url else { return .failure(.unknown) }

        var urlRequest = URLRequest(url: url)
        urlRequest.httpMethod = request.method.rawValue
        if let timeout = request.timeout {
            urlRequest.timeoutInterval = timeout / .seconds(1)
        }
        for (name, value) in request.headers {
            urlRequest.setValue(value, forHTTPHeaderField: name)
        }
        if let body = request.body {
            do {
                urlRequest.httpBody = try ServerJSON.makeEncoder().encode(body)
            } catch {
                return .failure(.serialization)
            }
            urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        urlRequest.setValue(accept, forHTTPHeaderField: "Accept")
        urlRequest.setValue(deviceId, forHTTPHeaderField: HTTPHeader.deviceId)
        if let sessionId = sessionIds.currentSessionId(), sessionId >= 0 {
            urlRequest.setValue(String(sessionId), forHTTPHeaderField: HTTPHeader.sessionId)
        } else {
            urlRequest.setValue(nil, forHTTPHeaderField: HTTPHeader.sessionId)
        }
        urlRequest.setValue("ios", forHTTPHeaderField: HTTPHeader.platform)
        urlRequest.setValue(configuration.appVersion, forHTTPHeaderField: HTTPHeader.appVersion)
        urlRequest.setValue(bearer.map { "Bearer \($0)" }, forHTTPHeaderField: HTTPHeader.authorization)
        // 응답 request ID는 서버가 만듭니다. 클라이언트가 만들지 않습니다.
        urlRequest.setValue(nil, forHTTPHeaderField: HTTPHeader.requestId)
        return .success(urlRequest)
    }

    // URLComponents는 쿼리 값의 +를 그대로 두는데 서버는 +를 공백으로 읽습니다.
    private static func percentEncoded(_ item: URLQueryItem) -> URLQueryItem {
        let encode = { (text: String) in text.addingPercentEncoding(withAllowedCharacters: unreserved) ?? text }
        return URLQueryItem(name: encode(item.name), value: item.value.map(encode))
    }

    // .alphanumerics는 한글 같은 비 ASCII 문자도 포함해 인코딩하지 않으므로 RFC 3986의 비예약 문자를 직접 적습니다.
    private static let unreserved = CharacterSet(
        charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"
    )
}

enum HTTPHeader {
    static let deviceId = "X-Manyak-Device-Id"
    static let sessionId = "X-Manyak-Session-Id"
    static let platform = "X-Manyak-Platform"
    static let appVersion = "X-Manyak-App-Version"
    static let requestId = "X-Manyak-Request-Id"
    static let authorization = "Authorization"
}
