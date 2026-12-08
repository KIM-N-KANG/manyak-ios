import Foundation
import ManyakCommon
import ManyakNetwork
import ManyakTesting
import Synchronization
import Testing

@testable import ManyakAuth

/// 불린 횟수를 세는 가입 안내 기록 대역입니다. `gate`를 주면 기록하는 동안 테스트가 열 때까지 붙잡힙니다.
final class CountingSignupOnboarding: SignupOnboardingWriter {
    private let count = Mutex(0)
    private let gate: Latch?

    init(gate: Latch? = nil) {
        self.gate = gate
    }

    var calls: Int {
        count.withLock { $0 }
    }

    func markPending() async {
        count.withLock { $0 += 1 }
        await gate?.wait()
    }
}

final class StubHolder: Sendable {
    private let stubs = Mutex<[HTTPStub]>([])

    func hold(_ stub: HTTPStub) {
        stubs.withLock { $0.append(stub) }
    }
}

@Suite("가입 대기의 동의 완료와 취소")
struct SignupCompletionTests {
    private let clock = ManualClock()
    private let storage = FakeTokenStorage()
    private let onboarding = CountingSignupOnboarding()
    /// 대역이 해제되면 세션이 무효가 되므로 테스트가 끝날 때까지 잡아 둡니다.
    private let stubs = StubHolder()
    private let gate: SessionGate
    private let vault: SessionTokenVault
    private let appleSignIns = makeAppleSignInRecord()

    init() async {
        gate = SessionGate(clock: clock)
        vault = SessionTokenVault(storage: storage)
        await gate.reopen(notice: nil)
    }

    private static let consentRequired = HTTPStub.Response.json(
        #"""
        {"status":"CONSENT_REQUIRED","consentToken":"code-1","expiresAt":"2026-10-16T00:10:00Z","isNewUser":true,
        "consents":{"terms":{"requiredVersion":"v1.4","needsConsent":true},
        "privacy":{"requiredVersion":"v1.8","needsConsent":false},
        "age14":{"requiredVersion":"1","needsConsent":true}}}
        """#
    )

    private static func issued(isNewUser: Bool) -> HTTPStub.Response {
        .json(
            #"{"accessToken":"access-1","refreshToken":"refresh-1","expiresIn":1800,"tokenType":"Bearer","isNewUser":"#
                + "\(isNewUser)}"
        )
    }

    private static let required = [
        RequiredConsent(item: .age14, version: "1"),
        RequiredConsent(item: .terms, version: "v1.4"),
    ]

    /// 첫 요청은 가입 대기 응답이고 이후 요청은 `complete`가 답합니다.
    private func pendingSignIn(
        provider: AuthProvider = .google,
        identity: FakeProviderIdentity = FakeProviderIdentity(),
        complete: @escaping @Sendable (URLRequest) async -> HTTPStub.Response
    ) async throws -> (SocialSignIn, HTTPStub) {
        let stub = HTTPStub { request in
            request.url?.path().hasSuffix("/auth/social/complete") == true
                ? await complete(request) : Self.consentRequired
        }
        stubs.hold(stub)
        let client = makeClient(stub)
        let tokens = SessionTokenProvider(gate: gate, vault: vault, client: client, clock: clock)
        let signIn = SocialSignIn(
            gate: gate,
            tokens: tokens,
            client: client,
            identity: identity,
            appleSignIns: appleSignIns,
            signupOnboarding: [onboarding]
        )
        _ = try await signIn.signIn(with: provider).get()
        return (signIn, stub)
    }

    @Test("동의한 버전과 대기 코드를 보내고 토큰을 저장한 뒤 회원을 공개하고 대기를 지운다")
    func completionStoresTokens() async throws {
        let (signIn, stub) = try await pendingSignIn { _ in Self.issued(isNewUser: true) }

        try await signIn.completeSignup(consenting: Self.required).get()

        let request = try #require(stub.requests.last)
        #expect(request.url?.path() == "/api/v1/auth/social/complete")
        #expect(request.value(forHTTPHeaderField: "X-Manyak-Consent-Token") == "code-1")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        let body = try #require(request.httpBody)
        #expect(try JSONSerialization.jsonObject(with: body) as? [String: String] == ["age14": "1", "terms": "v1.4"])
        #expect(storage.item.isAvailable)
        #expect(await gate.state == .member)
        #expect(signIn.pendingSignup == nil)
        #expect(onboarding.calls == 1)
    }

    @Test("Apple로 시작한 가입을 마치면 회원을 공개하기 전에 Apple 세션임을 남긴다")
    func appleCompletionRecordsAppleSession() async throws {
        let apple = ProviderCredential.apple(
            identityToken: "apple-token",
            nonce: AppleNonce(raw: "raw-nonce"),
            authorizationCode: nil,
            userID: "apple-user"
        )
        let identity = FakeProviderIdentity(.success(apple))
        let (signIn, stub) = try await pendingSignIn(provider: .apple, identity: identity) { _ in
            Self.issued(isNewUser: true)
        }
        #expect(appleSignIns.userID == nil)

        try await signIn.completeSignup(consenting: Self.required).get()

        let first = try #require(stub.requests.first?.httpBody)
        #expect(
            try JSONSerialization.jsonObject(with: first) as? [String: String]
                == ["idToken": "apple-token", "nonce": "raw-nonce"]
        )
        #expect(appleSignIns.userID == "apple-user")
        #expect(await gate.state == .member)
    }

    @Test("기존 계정의 토큰이면 가입 안내를 기록하지 않는다")
    func existingAccountSkipsOnboarding() async throws {
        let (signIn, _) = try await pendingSignIn { _ in Self.issued(isNewUser: false) }

        try await signIn.completeSignup(consenting: Self.required).get()

        #expect(onboarding.calls == 0)
    }

    @Test(
        "대기 코드가 무효이거나 약관이 바뀌었으면 대기를 지우고 로그인 화면에 다시 로그인 안내를 남긴다",
        arguments: [
            (#"{"code":"CONSENT_TOKEN_INVALID"}"#, 401, SessionEndNotice.signupExpired),
            (#"{"code":"CONSENT_VERSION_MISMATCH"}"#, 400, .signupOutdated),
            (#"{"code":"CONSENT_REQUIRED_MISSING"}"#, 400, .signupOutdated),
        ]
    )
    func restartRequired(body: String, status: Int, notice: SessionEndNotice) async throws {
        let (signIn, _) = try await pendingSignIn { _ in .json(body, status: status) }

        let result = try await signIn.completeSignup(consenting: Self.required)

        #expect(result.failure == .unauthorized)
        #expect(signIn.pendingSignup == nil)
        #expect(await gate.state == .guest(notice: notice))
        #expect(storage.item == .absent)
    }

    @Test(
        "일시 실패와 그 밖의 거절은 대기를 유지해 같은 시트에서 다시 제출할 수 있다",
        arguments: [
            (#"{"code":"INTERNAL_SERVER_ERROR"}"#, 500),
            (#"{"code":"BAD_REQUEST"}"#, 400),
        ]
    )
    func otherFailureKeepsPending(body: String, status: Int) async throws {
        let (signIn, _) = try await pendingSignIn { _ in .json(body, status: status) }

        let result = try await signIn.completeSignup(consenting: Self.required)

        #expect(result.failure == .server(status: status, code: try #require(Self.code(in: body)), requestId: nil))
        #expect(signIn.pendingSignup == PendingSignup(required: Self.required))
        #expect(await gate.state == .guest(notice: nil))
    }

    @Test("대기가 없으면 요청하지 않는다")
    func noPendingSkipsRequest() async throws {
        let (signIn, stub) = try await pendingSignIn { _ in Self.issued(isNewUser: true) }
        signIn.cancelSignup()

        let result = try await signIn.completeSignup(consenting: Self.required)

        #expect(result.failure == .unauthorized)
        #expect(stub.requests.count == 1)
        #expect(await gate.state == .guest(notice: nil))
    }

    @Test("같은 코드의 늦은 거절은 먼저 끝난 가입의 회원 공개를 덮지 않는다")
    func lateRejectionKeepsMember() async throws {
        let latch = Latch()
        let calls = Mutex(0)
        let (signIn, stub) = try await pendingSignIn { _ in
            let call = calls.withLock { calls in
                calls += 1
                return calls
            }
            if call == 1 {
                await latch.wait()
                return .json(#"{"code":"CONSENT_TOKEN_INVALID"}"#, status: 401)
            }
            return Self.issued(isNewUser: true)
        }
        let first = Task { try await signIn.completeSignup(consenting: Self.required) }
        #expect(await waitUntil { stub.requests.count == 2 })

        try await signIn.completeSignup(consenting: Self.required).get()
        latch.open()

        #expect(try await first.value.failure == .unauthorized)
        #expect(await gate.state == .member)
    }

    @Test("회원을 공개한 뒤 대기를 지우기 전에 같은 코드의 거절이 와도 회원 공개를 덮지 않는다")
    func rejectionBeforePendingClearKeepsMember() async throws {
        let latch = Latch()
        let onboarding = CountingSignupOnboarding(gate: latch)
        let calls = Mutex(0)
        let stub = HTTPStub { request in
            guard request.url?.path().hasSuffix("/auth/social/complete") == true else { return Self.consentRequired }
            let call = calls.withLock { calls in
                calls += 1
                return calls
            }
            return call == 1 ? Self.issued(isNewUser: true) : .json(#"{"code":"CONSENT_TOKEN_INVALID"}"#, status: 401)
        }
        stubs.hold(stub)
        let client = makeClient(stub)
        let tokens = SessionTokenProvider(gate: gate, vault: vault, client: client, clock: clock)
        let signIn = SocialSignIn(
            gate: gate,
            tokens: tokens,
            client: client,
            identity: FakeProviderIdentity(),
            appleSignIns: appleSignIns,
            signupOnboarding: [onboarding]
        )
        _ = try await signIn.signIn(with: .google).get()
        let first = Task { try await signIn.completeSignup(consenting: Self.required) }
        #expect(await waitUntil { onboarding.calls == 1 })

        let second = try await signIn.completeSignup(consenting: Self.required)
        latch.open()

        #expect(second.failure == .unauthorized)
        try await first.value.get()
        #expect(await gate.state == .member)
        #expect(signIn.pendingSignup == nil)
    }

    @Test("대기 흐름은 지금 값부터 공개, 취소와 새 로그인의 변경을 차례로 보낸다")
    func pendingUpdates() async throws {
        let (signIn, _) = try await pendingSignIn { _ in Self.issued(isNewUser: true) }
        var updates = signIn.pendingSignups().makeAsyncIterator()
        #expect(await updates.next() == .some(PendingSignup(required: Self.required)))

        signIn.cancelSignup()
        #expect(await updates.next() == .some(nil))

        _ = try await signIn.signIn(with: .kakao).get()
        #expect(await updates.next() == .some(PendingSignup(required: Self.required)))
    }

    @Test("종료 정리가 시작됐으면 가입을 완료하지 않고 대기를 버린다")
    func closedBarrierDropsPending() async throws {
        let (signIn, stub) = try await pendingSignIn { _ in Self.issued(isNewUser: true) }
        await gate.closeBarrier()

        let result = try await signIn.completeSignup(consenting: Self.required)

        #expect(result.failure == .unauthorized)
        #expect(stub.requests.count == 1)
        #expect(signIn.pendingSignup == nil)
        #expect(storage.item == .absent)
    }

    private static func code(in body: String) -> String? {
        let data = Data(body.utf8)
        return (try? JSONSerialization.jsonObject(with: data) as? [String: String])?["code"]
    }
}

extension TokenReadResult {
    fileprivate var isAvailable: Bool {
        if case .available = self { return true }
        return false
    }
}
