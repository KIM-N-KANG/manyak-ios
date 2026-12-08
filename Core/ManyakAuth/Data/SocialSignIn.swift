import Foundation
import ManyakCommon
import ManyakNetwork
import Synchronization

/// 제공자 로그인과 소셜 서버 인증입니다. 앱 조립 객체가 하나만 만들어 로그인 화면에 넘깁니다.
///
/// 제공자 SDK의 신원 인증과 서버 로그인을 나누고 서버에는 신원 증명만 보냅니다. 서버 요청은 `SessionGate`의 인증 작업이라
/// 종료가 시작되면 취소되고 늦은 결과는 반영하지 않습니다. 실패를 자동으로 다시 보내지 않습니다.
public final class SocialSignIn: Sendable {
    private let gate: SessionGate
    private let server: SocialServer
    private let identity: any ProviderIdentity
    private let pending: PendingSignupStore
    /// 진행 중인 로그인이 있는지입니다. 게스트 세대 안의 두 로그인은 세대로 구분되지 않아 하나만 둡니다.
    private let isSigningIn = Mutex(false)

    /// 서버 인증은 무인증 `client`로 보냅니다. 토큰은 `tokens`가 저장하고 회원을 공개합니다.
    /// 새 계정의 토큰을 저장하면 `signupOnboarding`을 모두 부릅니다. 토큰을 저장하기 전에 Apple 로그인 여부를 `appleSignIns`에 남깁니다.
    public init(
        gate: SessionGate,
        tokens: SessionTokenProvider,
        client: HTTPClient,
        identity: any ProviderIdentity,
        appleSignIns: AppleSignInRecord,
        signupOnboarding: [any SignupOnboardingWriter] = []
    ) {
        let pending = PendingSignupStore()
        self.gate = gate
        self.identity = identity
        self.pending = pending
        server = SocialServer(
            gate: gate,
            tokens: tokens,
            client: client,
            pending: pending,
            appleSignIns: appleSignIns,
            signupOnboarding: signupOnboarding
        )
    }

    /// 동의를 기다리는 가입입니다. 프로세스 메모리에만 있어 앱을 다시 시작하면 없습니다.
    public var pendingSignup: PendingSignup? {
        pending.signup
    }

    /// 지금 가입 대기부터 바뀔 때마다 받는 흐름입니다. 루트는 값이 있는 동안 로그인 화면 위에 가입 동의 시트를 둡니다.
    /// 가입 완료, 취소, 대기 만료와 새 로그인이 값을 지웁니다.
    public func pendingSignups() -> AsyncStream<PendingSignup?> {
        pending.updates()
    }

    /// `provider`의 SDK에서 신원 증명을 받아 서버에 로그인합니다. 사용자가 제공자 화면을 닫으면 `providerCancelled`입니다.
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
        let credential: ProviderCredential
        switch await identity.credential(for: provider) {
        case .success(let value): credential = value
        case .failure(let error): return .failure(error)
        }
        if Task.isCancelled { throw CancellationError() }
        let server = server
        guard let task = await gate.start(work, { await server.signIn(provider, credential, for: work) }) else {
            return .failure(.unauthorized)
        }
        let result = await task.value
        if Task.isCancelled { throw CancellationError() }
        return result
    }

    /// 가입 대기에 `consents`의 버전으로 동의하고 가입을 완료합니다. 성공하면 토큰을 저장하고 회원을 공개한 뒤 대기를 지웁니다.
    ///
    /// 대기 코드가 만료됐거나 그 사이 약관이 바뀌었으면 대기를 지우고 로그인 화면에 종료 안내를 남긴 뒤 `unauthorized`입니다.
    /// 소셜 인증을 자동으로 다시 하지 않습니다. 그 밖의 실패는 대기를 유지하므로 같은 시트에서 다시 제출할 수 있습니다.
    /// 대기가 이미 없으면 요청하지 않고 `unauthorized`입니다.
    public func completeSignup(
        consenting consents: [RequiredConsent]
    ) async throws(CancellationError) -> DomainResult<Void> {
        guard let submission = pending.submission else { return .failure(.unauthorized) }
        let (code, appleUserID) = (submission.code, submission.appleUserID)
        guard let work = await gate.begin() else {
            // 종료 정리가 시작됐으면 시트가 제출 중으로 멈추지 않게 대기를 버립니다.
            pending.clear(ifCode: code)
            return .failure(.unauthorized)
        }
        let server = server
        let task = await gate.start(work) {
            await server.complete(code: code, appleUserID: appleUserID, consents: consents, for: work)
        }
        guard let task else {
            pending.clear(ifCode: code)
            return .failure(.unauthorized)
        }
        let result = await task.value
        if Task.isCancelled { throw CancellationError() }
        return result
    }

    /// 동의하지 않고 가입을 그만둡니다. 서버의 대기 코드는 만료로 사라지므로 요청하지 않습니다.
    public func cancelSignup() {
        pending.clear()
    }
}

/// 소셜 서버 인증의 의존과 상태 없는 단계입니다. 인증 작업으로 등록돼 장벽이 닫히면 취소됩니다.
private struct SocialServer: Sendable {
    let gate: SessionGate
    let tokens: SessionTokenProvider
    let client: HTTPClient
    let pending: PendingSignupStore
    let appleSignIns: AppleSignInRecord
    let signupOnboarding: [any SignupOnboardingWriter]

    func signIn(
        _ provider: AuthProvider,
        _ credential: ProviderCredential,
        for work: SessionWork
    ) async -> DomainResult<SignInOutcome> {
        let response: DomainResult<SocialAuthResponse>
        do {
            response = try await client.send(
                HTTPRequest(.post, "auth/social/\(provider.rawValue)", body: SocialAuthBody(credential)),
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
                return await adopt(issued, appleUserID: credential.appleUserID, for: work)
            case "CONSENT_REQUIRED":
                guard let code = body.consentToken, !code.isEmpty, let required = body.consents?.required,
                    !required.isEmpty
                else { return .failure(.serialization) }
                let signup = PendingSignup(required: required, isExistingMember: body.isNewUser == false)
                return await awaitConsent(code: code, appleUserID: credential.appleUserID, signup: signup, for: work)
            default:
                return .failure(.serialization)
            }
        case .failure(let error):
            return .failure(error)
        }
    }

    func complete(
        code: String,
        appleUserID: String?,
        consents: [RequiredConsent],
        for work: SessionWork
    ) async -> DomainResult<Void> {
        let response: DomainResult<IssuedTokens>
        do {
            response = try await client.send(
                HTTPRequest(
                    .post,
                    "auth/social/complete",
                    headers: ["X-Manyak-Consent-Token": code],
                    body: SignupConsentBody(consents)
                ),
                decoding: IssuedTokens.self
            )
        } catch {
            // 장벽이 닫혔습니다. 정리가 끝난 로그인 화면에 쓸 수 없는 대기가 남지 않게 지웁니다.
            pending.clear(ifCode: code)
            return .failure(.unauthorized)
        }
        switch response {
        case .success(let issued):
            let result = await adopt(issued, appleUserID: appleUserID, for: work)
            // 서버가 코드를 소비했으므로 저장에 실패했어도 같은 코드로 다시 보낼 수 없습니다.
            // 회원을 공개한 뒤에 지워야 루트가 대기 해제를 가입 취소로 보고 로그인 화면을 먼저 열지 않습니다.
            pending.clear(ifCode: code)
            return result.map { _ in () }
        case .failure(let error):
            guard let notice = Self.restartNotice(for: error) else { return .failure(error) }
            let pending = pending
            _ = await gate.commitIsolated(work) { gate in
                // 같은 코드의 다른 제출이 먼저 회원을 공개했으면 대기를 지우기 전이라도 그 결과를 덮지 않습니다.
                guard case .guest = gate.state, pending.clear(ifCode: code) else { return false }
                gate.publish(.guest(notice: notice))
                return true
            }
            return .failure(.unauthorized)
        }
    }

    /// 소셜 인증부터 다시 해야 하는 실패의 안내입니다. 400은 코드를 소비하지 않지만 버전만 바꿔 다시 보내지 않습니다.
    private static func restartNotice(for error: DomainError) -> SessionEndNotice? {
        switch error {
        case .unauthorized:
            .signupExpired
        case .server(400, "CONSENT_VERSION_MISMATCH", _), .server(400, "CONSENT_REQUIRED_MISSING", _):
            .signupOutdated
        default:
            nil
        }
    }

    /// 회원을 공개하기 전에 Apple 로그인 여부를 남겨야 회원 공개를 보고 시작하는 인증 철회 확인이 이 세션을 놓치지 않습니다.
    /// 세대 확인과 같은 격리 안에서 써서 종료 정리가 회원 suite를 지운 뒤에 늦게 도착한 결과가 다시 쓰지 않게 합니다.
    private func adopt(
        _ issued: IssuedTokens,
        appleUserID: String?,
        for work: SessionWork
    ) async -> DomainResult<SignInOutcome> {
        let appleSignIns = appleSignIns
        let persistence = await tokens.adopt(issued, for: work) {
            appleSignIns.record(appleUserID: appleUserID)
        }
        switch persistence {
        case .stored:
            if issued.isNewUser {
                for writer in signupOnboarding {
                    await writer.markPending()
                }
            }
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
        appleUserID: String?,
        signup: PendingSignup,
        for work: SessionWork
    ) async -> DomainResult<SignInOutcome> {
        let pending = pending
        let published = await gate.commitIsolated(work) { gate in
            pending.publish(code: code, appleUserID: appleUserID, signup: signup)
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
    private typealias Observer = AsyncStream<PendingSignup?>.Continuation

    /// 대기 코드와 공개 항목, Apple로 로그인한 대기이면 그 Apple 사용자 식별자입니다.
    struct Submission: Sendable {
        let code: String
        let appleUserID: String?
        let signup: PendingSignup
    }

    private struct Box {
        var value: Submission?
        var observers: [UInt64: Observer] = [:]
        var lastID: UInt64 = 0
    }

    private let box = Mutex(Box())

    deinit {
        for observer in box.withLock({ Array($0.observers.values) }) {
            observer.finish()
        }
    }

    var signup: PendingSignup? {
        box.withLock { $0.value?.signup }
    }

    /// 가입 완료 요청에 쓰는 값입니다. `code`는 `X-Manyak-Consent-Token`입니다.
    var submission: Submission? {
        box.withLock { $0.value }
    }

    /// 공개 항목만 내보냅니다. 화면은 마지막 값만 쓰므로 밀린 값은 버립니다.
    func updates() -> AsyncStream<PendingSignup?> {
        let (stream, continuation) = AsyncStream.makeStream(
            of: PendingSignup?.self,
            bufferingPolicy: .bufferingNewest(1)
        )
        let id = box.withLock { box in
            box.lastID &+= 1
            box.observers[box.lastID] = continuation
            // 등록과 첫 값을 같은 잠금 안에서 넣어야 사이에 바뀐 값을 놓치거나 뒤집어 받지 않습니다.
            continuation.yield(box.value?.signup)
            return box.lastID
        }
        continuation.onTermination = { [weak self] _ in
            self?.box.withLock { _ = $0.observers.removeValue(forKey: id) }
        }
        return stream
    }

    func publish(code: String, appleUserID: String?, signup: PendingSignup) {
        box.withLock { box in
            box.value = Submission(code: code, appleUserID: appleUserID, signup: signup)
            Self.notify(box)
        }
    }

    func clear() {
        box.withLock { box in
            guard box.value != nil else { return }
            box.value = nil
            Self.notify(box)
        }
    }

    /// `code`의 대기가 아직 남아 있을 때만 지웁니다. 지웠으면 `true`입니다.
    @discardableResult
    func clear(ifCode code: String) -> Bool {
        box.withLock { box in
            guard box.value?.code == code else { return false }
            box.value = nil
            Self.notify(box)
            return true
        }
    }

    /// 잠금 안에서 보내야 두 변경의 값이 관찰자에게 거꾸로 닿지 않습니다. `yield`는 받는 쪽 코드를 실행하지 않습니다.
    private static func notify(_ box: Box) {
        for observer in box.observers.values {
            observer.yield(box.value?.signup)
        }
    }
}

/// Google과 Kakao는 `idToken`만 보냅니다. 값이 없는 필드는 본문에서 빠집니다.
private struct SocialAuthBody: Encodable, Sendable {
    let idToken: String
    let nonce: String?
    let authorizationCode: String?

    init(_ credential: ProviderCredential) {
        idToken = credential.idToken
        nonce = credential.nonce
        authorizationCode = credential.authorizationCode
    }
}

/// 동의한 항목의 버전입니다. 빠진 항목은 보내지 않습니다. 광고 동의 답은 싣지 않습니다.
private struct SignupConsentBody: Encodable, Sendable {
    let terms: String?
    let privacy: String?
    let age14: String?

    init(_ consents: [RequiredConsent]) {
        func version(of item: ConsentItem) -> String? {
            consents.first { $0.item == item }?.version
        }
        terms = version(of: .terms)
        privacy = version(of: .privacy)
        age14 = version(of: .age14)
    }
}

/// `status`에 따라 있는 필드가 다릅니다. `expiresAt`은 받지 않습니다. 대기 만료는 서버가 판정합니다.
/// `isNewUser`는 가입 대기에서 계정이 아직 없는지입니다. 없으면 신규로 보고 가입 동의 시트를 그대로 둡니다.
private struct SocialAuthResponse: Decodable, Sendable {
    let status: String
    let token: IssuedTokens?
    let consentToken: String?
    let isNewUser: Bool?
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
