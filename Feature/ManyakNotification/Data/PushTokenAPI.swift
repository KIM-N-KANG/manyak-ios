import ManyakCommon
import ManyakNetwork

/// 서버의 기기 푸시 토큰 등록과 삭제입니다.
protocol PushTokenRequesting: Sendable {
    func register(_ token: String) async throws(CancellationError) -> DomainResult<Void>
    func delete(_ token: String) async throws(CancellationError) -> DomainResult<Void>
}

/// `PUT`과 `DELETE users/me/push-tokens`입니다. 토큰은 요청 로그에 남지 않도록 본문에 싣습니다.
public struct PushTokenAPI: PushTokenRequesting {
    private let client: AuthorizedHTTPClient

    public init(client: AuthorizedHTTPClient) {
        self.client = client
    }

    func register(_ token: String) async throws(CancellationError) -> DomainResult<Void> {
        try await client.send(
            HTTPRequest(
                .put,
                "users/me/push-tokens",
                body: RegisterBody(token: token, platform: "IOS"),
                mapError: Self.registerError
            )
        )
    }

    /// 필수 동의가 필요한 회원의 403은 정지가 아니므로 정지 계정 종료로 넘기지 않습니다. 그 밖의 403은 기본 변환대로 정지입니다.
    @Sendable
    static func registerError(_ response: HTTPErrorResponse) -> DomainError {
        response.status == 403 && response.code == "CONSENT_REQUIRED"
            ? .server(status: response.status, code: response.code, requestId: response.requestId)
            : response.defaultError
    }

    func delete(_ token: String) async throws(CancellationError) -> DomainResult<Void> {
        try await client.send(HTTPRequest(.delete, "users/me/push-tokens", body: DeleteBody(token: token)))
    }
}

private struct RegisterBody: Encodable, Sendable {
    let token: String
    let platform: String
}

private struct DeleteBody: Encodable, Sendable {
    let token: String
}
