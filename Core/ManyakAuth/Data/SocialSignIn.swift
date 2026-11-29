import Foundation
import ManyakCommon
import ManyakNetwork
import Synchronization

/// 제공자 로그인과 소셜 서버 인증입니다. 앱 조립 객체가 하나만 만들어 로그인 화면에 넘깁니다.
///
/// 제공자 SDK의 신원 인증과 서버 로그인을 나누고 서버에는 ID 토큰만 보냅니다. 서버 요청은 `SessionGate`의 인증 작업이라
/// 종료가 시작되면 취소되고 늦은 결과는 반영하지 않습니다. 실패를 자동으로 다시 보내지 않습니다.
public final class SocialSignIn: Sendable {
    private let gate: SessionGate
    private let server: SocialServer
    private let identity: any ProviderIdentity
    private let pending: PendingSignupStore
    /// 진행 중인 로그인이 있는지입니다. 게스트 세대 안의 두 로그인은 세대로 구분되지 않아 하나만 둡니다.
    private let isSigningIn = Mutex(false)

    /// 서버 인증은 무인증 `client`로 보냅니다. 토큰은 `tokens`가 저장하고 회원을 공개합니다.
    public convenience init(
        gate: SessionGate,
        tokens: SessionTokenProvider,
        client: HTTPClient,
        providers: ProviderSDK
    ) {
        self.init(gate: gate, tokens: tokens, client: client, identity: providers)
    }

    init(gate: SessionGate, tokens: SessionTokenProvider, client: HTTPClient, identity: any ProviderIdentity) {
        let pending = PendingSignupStore()
        self.gate = gate
        self.identity = identity
        self.pending = pending
        server = SocialServer(gate: gate, tokens: tokens, client: client, pending: pending)
    }

    /// 동의를 기다리는 가입입니다. 프로세스 메모리에만 있어 앱을 다시 시작하면 없습니다.
    public var pendingSignup: PendingSignup? {
        pending.signup
    }

    /// `provider`의 SDK에서 ID 토큰을 받아 서버에 로그인합니다. 사용자가 제공자 화면을 닫으면 `providerCancelled`입니다.
    /// 종료 정리 중이거나 그 사이 세션이 바뀌었으면 결과를 반영하지 않고 `unauthorized`입니다.
    /// 이미 진행 중인 로그인이 있으면 시작하지 않고 안내 없는 `providerCancelled`입니다.
    public func signIn(with provider: AuthProvider) async throws(CancellationError) -> DomainResult<SignInOutcome> {
        let started = isSigningIn.withLock { isSigningIn in
            defer { isSigningIn = true }
            return !isSigningIn
        }
        guard started else { return .failure(.providerCancelled) }
        defer { isSigningIn.withLock { $0 = false } }
        // 공유 기기에서 끝내지 않은 가입이 다음 로그인에 섞이지 않게 먼저 버립니다.
        pending.clear()
        guard let work = await gate.begin() else { return .failure(.unauthorized) }
        let idToken: String
        switch await identity.idToken(for: provider) {
        case .success(let token): idToken = token
        case .failure(let error): return .failure(error)
        }
        if Task.isCancelled { throw CancellationError() }
        let server = server
        guard let task = await gate.start(work, { await server.signIn(provider, idToken: idToken, for: work) }) else {
            return .failure(.unauthorized)
        }
        let result = await task.value
        if Task.isCancelled { throw CancellationError() }
        return result
    }
}

/// 소셜 서버 인증의 의존과 상태 없는 단계입니다. 인증 작업으로 등록돼 장벽이 닫히면 취소됩니다.
private struct SocialServer: Sendable {
    let gate: SessionGate
    let tokens: SessionTokenProvider
    let client: HTTPClient
    let pending: PendingSignupStore

    func signIn(_ provider: AuthProvider, idToken: String, for work: SessionWork) async -> DomainResult<SignInOutcome> {
        let response: DomainResult<SocialAuthResponse>
        do {
            response = try await client.send(
                HTTPRequest(.post, "auth/social/\(provider.rawValue)", body: SocialAuthBody(idToken: idToken)),
                decoding: SocialAuthResponse.self
            )
        } catch {
            // 이 작업은 호출자의 취소와 관계없이 돌므로 취소는 장벽이 닫혔다는 뜻입니다.
            return .failure(.unauthorized)
        }
        switch response {
        case .success(let body):
            switch body.status {
            case "COMPLETED":
                guard let issued = body.token else { return .failure(.serialization) }
                return await adopt(issued, for: work)
            case "CONSENT_REQUIRED":
                guard let code = body.consentToken, !code.isEmpty, let required = body.consents?.required,
                    !required.isEmpty
                else { return .failure(.serialization) }
                return await awaitConsent(code: code, signup: PendingSignup(required: required), for: work)
            default:
                return .failure(.serialization)
            }
        case .failure(let error):
            return .failure(error)
        }
    }

    private func adopt(_ issued: IssuedTokens, for work: SessionWork) async -> DomainResult<SignInOutcome> {
        switch await tokens.adopt(issued, for: work) {
        case .stored:
            return .success(.member)
        case .writeFailed:
            // 서버에는 세션이 생겼지만 남기지 못했습니다. 종료 정리가 저장하지 못한 refresh 토큰으로 서버 로그아웃을 시도합니다.
            await gate.requestTermination(.tokenPersistenceFailed, for: work)
            return .failure(.unknown)
        case .sessionEnded:
            return .failure(.unauthorized)
        }
    }

    /// 토큰 없이 대기를 공개합니다. 공개와 세대 확인을 같은 격리 안에서 해야 종료 뒤에 대기가 남지 않습니다.
    private func awaitConsent(
        code: String,
        signup: PendingSignup,
        for work: SessionWork
    ) async -> DomainResult<SignInOutcome> {
        let pending = pending
        let published = await gate.commitIsolated(work) { gate in
            pending.publish(code: code, signup: signup)
            // 직전 세션의 종료 안내가 새 시트 뒤에 남지 않게 지웁니다.
            if case .guest(.some) = gate.state {
                gate.publish(.guest(notice: nil))
            }
            return true
        }
        return published == nil ? .failure(.unauthorized) : .success(.consentRequired(signup))
    }
}

/// 가입 대기 코드와 공개 항목입니다. 코드는 다른 API의 인증 수단이 아니며 디스크, 로그와 분석에 남기지 않습니다.
final class PendingSignupStore: Sendable {
    private let value = Mutex<(code: String, signup: PendingSignup)?>(nil)

    var signup: PendingSignup? {
        value.withLock { $0?.signup }
    }

    /// 가입 완료 요청의 `X-Manyak-Consent-Token` 값입니다.
    var consentToken: String? {
        value.withLock { $0?.code }
    }

    func publish(code: String, signup: PendingSignup) {
        value.withLock { $0 = (code, signup) }
    }

    func clear() {
        value.withLock { $0 = nil }
    }
}

private struct SocialAuthBody: Encodable, Sendable {
    let idToken: String
}

/// `status`에 따라 있는 필드가 다릅니다. `expiresAt`과 `isNewUser`는 받지 않습니다. 대기 만료는 서버가 판정합니다.
private struct SocialAuthResponse: Decodable, Sendable {
    let status: String
    let token: IssuedTokens?
    let consentToken: String?
    let consents: SignupConsents?
}

private struct SignupConsents: Decodable, Sendable {
    struct Status: Decodable, Sendable {
        let requiredVersion: String?
        let needsConsent: Bool?
    }

    let age14: Status?
    let terms: Status?
    let privacy: Status?

    /// 동의가 필요한 항목입니다. 한 항목이라도 빠졌거나 버전이 비었으면 `nil`이며 그런 응답으로 동의를 받지 않습니다.
    var required: [RequiredConsent]? {
        var required: [RequiredConsent] = []
        for item in ConsentItem.allCases {
            guard let status = status(of: item), let needsConsent = status.needsConsent,
                let version = status.requiredVersion, !version.isEmpty
            else { return nil }
            if needsConsent {
                required.append(RequiredConsent(item: item, version: version))
            }
        }
        return required
    }

    private func status(of item: ConsentItem) -> Status? {
        switch item {
        case .age14: age14
        case .terms: terms
        case .privacy: privacy
        }
    }
}
