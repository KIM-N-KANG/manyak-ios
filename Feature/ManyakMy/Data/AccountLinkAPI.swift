import Foundation
import ManyakAuth
import ManyakCommon
import ManyakNetwork

/// 재인증과 연동 요청입니다. 재인증 enum은 대문자, 연동 경로의 제공자는 소문자입니다.
///
/// 연동 코드는 이 요청 사이의 지역 값으로만 두고 화면, 로그와 분석에 싣지 않습니다.
public struct AccountLinkAPI: Sendable {
    private let client: AuthorizedHTTPClient

    public init(client: AuthorizedHTTPClient) {
        self.client = client
    }

    func reauthenticate(
        _ provider: AuthProvider,
        idToken: String
    ) async throws(CancellationError) -> DomainResult<String> {
        let request = HTTPRequest(
            .post,
            "auth/links/reauth",
            body: ReauthBody(provider: provider.rawValue.uppercased(), idToken: idToken),
            mapError: Self.mapError
        )
        return try await client.send(request, decoding: ReauthDTO.self).map(\.linkCode)
    }

    func link(
        _ provider: AuthProvider,
        idToken: String,
        linkCode: String
    ) async throws(CancellationError) -> DomainResult<Void> {
        let request = HTTPRequest(
            .post,
            "auth/links/\(provider.rawValue)",
            headers: ["X-Manyak-Link-Code": linkCode],
            body: LinkBody(idToken: idToken),
            mapError: Self.mapError
        )
        return try await client.send(request)
    }

    /// 연동의 403은 재인증 실패와 소셜 토큰 무효라 정지로 바꾸지 않습니다. 401만 인증 거절입니다.
    @Sendable static func mapError(_ response: HTTPErrorResponse) -> DomainError {
        response.status == 401
            ? .unauthorized : .server(status: response.status, code: response.code, requestId: response.requestId)
    }
}

struct ReauthBody: Encodable, Sendable {
    let provider: String
    let idToken: String
}

struct ReauthDTO: Decodable, Sendable {
    let linkCode: String
}

struct LinkBody: Encodable, Sendable {
    let idToken: String
}

/// 현재 제공자로 다시 인증해 받은 연동 코드로 대상 제공자를 연동합니다.
///
/// 두 제공자 모두 SDK의 이전 로그인 복원 없이 제공자 화면을 거쳐 새 ID 토큰을 받습니다. 토큰과 연동 코드는
/// 이 요청 사이의 지역 값으로만 둡니다.
public struct AccountLinker: AccountLinking {
    private let api: AccountLinkAPI
    private let identity: any ProviderIdentity

    public init(api: AccountLinkAPI, identity: any ProviderIdentity) {
        self.api = api
        self.identity = identity
    }

    func link(current: AuthProvider, target: AuthProvider) async throws(CancellationError) -> DomainResult<Void> {
        let currentToken = await identity.idToken(for: current)
        if Task.isCancelled { throw CancellationError() }
        guard case .success(let currentToken) = currentToken else { return currentToken.map { _ in () } }
        let linkCode = try await api.reauthenticate(current, idToken: currentToken)
        guard case .success(let linkCode) = linkCode else { return linkCode.map { _ in () } }
        let targetToken = await identity.idToken(for: target)
        if Task.isCancelled { throw CancellationError() }
        guard case .success(let targetToken) = targetToken else { return targetToken.map { _ in () } }
        return try await api.link(target, idToken: targetToken, linkCode: linkCode)
    }
}
