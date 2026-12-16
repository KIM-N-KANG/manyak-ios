import ManyakCommon

/// 게스트도 받는 요청의 클라이언트입니다. 게스트면 토큰 없이, 그 밖에는 `AuthorizedHTTPClient`로 보냅니다.
///
/// 회원의 토큰 재발급 실패는 그대로 실패입니다. 익명으로 다시 보내면 회원이 자기 스토리를 남의 스토리로 보고,
/// 끝난 세션이 드러나지 않습니다.
public struct OptionalAuthHTTPClient: Sendable {
    private let client: HTTPClient
    private let authorized: AuthorizedHTTPClient
    private let isGuest: @Sendable () async -> Bool

    /// - Parameter isGuest: 게스트로 판정이 끝났을 때만 `true`입니다. 판정 전이나 종료 정리 중에는 `false`여야 합니다.
    public init(
        client: HTTPClient,
        authorized: AuthorizedHTTPClient,
        isGuest: @escaping @Sendable () async -> Bool
    ) {
        self.client = client
        self.authorized = authorized
        self.isGuest = isGuest
    }

    public func send<Response: Decodable & Sendable>(
        _ request: HTTPRequest,
        decoding type: Response.Type
    ) async throws(CancellationError) -> DomainResult<Response> {
        if await isGuest() { return try await client.send(request, decoding: type) }
        return try await authorized.send(request, decoding: type)
    }

    public func send(_ request: HTTPRequest) async throws(CancellationError) -> DomainResult<Void> {
        if await isGuest() { return try await client.send(request) }
        return try await authorized.send(request)
    }
}
