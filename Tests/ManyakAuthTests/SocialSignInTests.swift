import Foundation
import ManyakCommon
import ManyakNetwork
import ManyakTesting
import Synchronization
import Testing

@testable import ManyakAuth

/// 정해 둔 결과를 돌려주는 제공자 대역입니다. 받은 요청의 제공자를 기록합니다.
final class FakeProviderIdentity: ProviderIdentity {
    private let result: Mutex<DomainResult<ProviderCredential>>
    private let requested = Mutex<[AuthProvider]>([])
    private let onRequest: @Sendable () async -> Void

    init(
        _ result: DomainResult<ProviderCredential> = .success(.idToken("id-token-1")),
        onRequest: @escaping @Sendable () async -> Void = {}
    ) {
        self.result = Mutex(result)
        self.onRequest = onRequest
    }

    var providers: [AuthProvider] {
        requested.withLock { $0 }
    }

    func credential(for provider: AuthProvider) async -> DomainResult<ProviderCredential> {
        requested.withLock { $0.append(provider) }
        await onRequest()
        return result.withLock { $0 }
    }
}

@Suite("제공자 로그인과 소셜 서버 인증")
struct SocialSignInTests {
    private let clock = ManualClock()
    private let storage = FakeTokenStorage()
    private let gate: SessionGate
    private let vault: SessionTokenVault
    private let appleSignIns = makeAppleSignInRecord()

    init() async {
        gate = SessionGate(clock: clock)
        vault = SessionTokenVault(storage: storage)
        await gate.reopen(notice: .reauthenticationRequired)
    }

    private func signIn(_ stub: HTTPStub, identity: FakeProviderIdentity = FakeProviderIdentity()) -> SocialSignIn {
        let client = makeClient(stub)
        let tokens = SessionTokenProvider(gate: gate, vault: vault, client: client, clock: clock)
        return SocialSignIn(gate: gate, tokens: tokens, client: client, identity: identity, appleSignIns: appleSignIns)
    }

    private static let consentRequired = HTTPStub.Response.json(
        #"""
        {"status":"CONSENT_REQUIRED","consentToken":"code-1","expiresAt":"2026-10-16T00:10:00Z","isNewUser":true,
        "consents":{"terms":{"requiredVersion":"v1.4","needsConsent":true},
        "privacy":{"requiredVersion":"v1.8","needsConsent":false},
        "age14":{"requiredVersion":"1","needsConsent":true}}}
        """#
    )

    private static let completed = HTTPStub.Response.json(
        #"""
        {"status":"COMPLETED","token":{"accessToken":"access-1","refreshToken":"refresh-1","expiresIn":1800,
        "tokenType":"Bearer","isNewUser":false}}
        """#
    )

    @Test("완료 응답이면 ID 토큰만 제공자 경로로 보내고 토큰을 저장한 뒤 회원을 공개한다")
    func completedStoresTokens() async throws {
        let stub = HTTPStub { _ in Self.completed }

        let outcome = try await signIn(stub).signIn(with: .kakao).get()

        #expect(outcome == .member)
        #expect(stub.requests.map { $0.url?.path() } == ["/api/v1/auth/social/kakao"])
        let body = try #require(stub.requests.first?.httpBody)
        #expect(try JSONSerialization.jsonObject(with: body) as? [String: String] == ["idToken": "id-token-1"])
        #expect(stub.requests.first?.value(forHTTPHeaderField: "Authorization") == nil)
        let expected = StoredTokens(
            accessToken: "access-1",
            refreshToken: "refresh-1",
            expiresIn: 1800,
            receivedAt: clock.now().timeIntervalSince1970
        )
        #expect(storage.item == .available(expected))
        #expect(await gate.state == .member)
    }

    @Test("가입 대기 응답이면 토큰 없이 동의가 필요한 항목과 버전만 공개하고 직전 종료 안내를 지운다")
    func consentRequiredPublishesPending() async throws {
        let stub = HTTPStub { _ in Self.consentRequired }
        let signIn = signIn(stub)

        let outcome = try await signIn.signIn(with: .google).get()

        let expected = PendingSignup(required: [
            RequiredConsent(item: .age14, version: "1"),
            RequiredConsent(item: .terms, version: "v1.4"),
        ])
        #expect(outcome == .consentRequired(expected))
        #expect(signIn.pendingSignup == expected)
        #expect(storage.item == .absent)
        #expect(await gate.state == .guest(notice: nil))
        #expect(!expected.isExistingMember)
    }

    @Test(
        "가입 대기 응답의 신규 여부로 기존 회원의 재동의를 가리고 값이 없으면 신규로 본다",
        arguments: [(#","isNewUser":false"#, true), (#","isNewUser":true"#, false), ("", false)]
    )
    func consentRequiredMarksExistingMember(field: String, isExistingMember: Bool) async throws {
        let body =
            #"{"status":"CONSENT_REQUIRED","consentToken":"code-1""# + field
            + #","consents":{"terms":{"requiredVersion":"v1.5","needsConsent":true},"#
            + #""privacy":{"requiredVersion":"v1.8","needsConsent":false},"#
            + #""age14":{"requiredVersion":"1","needsConsent":false}}}"#
        let stub = HTTPStub { _ in .json(body) }
        let signIn = signIn(stub)

        let outcome = try await signIn.signIn(with: .kakao).get()

        let expected = PendingSignup(
            required: [RequiredConsent(item: .terms, version: "v1.5")],
            isExistingMember: isExistingMember
        )
        #expect(outcome == .consentRequired(expected))
        #expect(signIn.pendingSignup == expected)
    }

    @Test(
        "대기 응답의 동의 항목이 빠졌거나 필요한 항목이 없으면 대기를 공개하지 않고 응답 해석 실패로 끝낸다",
        arguments: [
            #"{"status":"CONSENT_REQUIRED","consentToken":"code-1","consents":{"terms":{"requiredVersion":"v1.4","needsConsent":true}}}"#,
            #"{"status":"CONSENT_REQUIRED","consents":{"terms":{"requiredVersion":"v1","needsConsent":true},"privacy":{"requiredVersion":"v1","needsConsent":true},"age14":{"requiredVersion":"1","needsConsent":true}}}"#,
            #"{"status":"CONSENT_REQUIRED","consentToken":"code-1","consents":{"terms":{"requiredVersion":"v1","needsConsent":false},"privacy":{"requiredVersion":"v1","needsConsent":false},"age14":{"requiredVersion":"1","needsConsent":false}}}"#,
            #"{"status":"COMPLETED"}"#,
            #"{"status":"LOCKED"}"#,
        ]
    )
    func malformedResponse(json: String) async throws {
        let stub = HTTPStub { _ in .json(json) }
        let signIn = signIn(stub)

        let result = try await signIn.signIn(with: .google)

        #expect(result.failure == .serialization)
        #expect(signIn.pendingSignup == nil)
        #expect(storage.item == .absent)
    }

    @Test("새 로그인은 시작할 때 이전 가입 대기를 버린다")
    func newSignInDiscardsPending() async throws {
        let responses = Mutex([Self.consentRequired, HTTPStub.Response.json(#"{"code":"UNAUTHORIZED"}"#, status: 401)])
        let stub = HTTPStub { _ in responses.withLock { $0.removeFirst() } }
        let signIn = signIn(stub)
        _ = try await signIn.signIn(with: .google)

        let result = try await signIn.signIn(with: .google)

        #expect(result.failure == .unauthorized)
        #expect(signIn.pendingSignup == nil)
    }

    @Test(
        "제공자가 설정되지 않았거나 사용자가 취소하면 서버에 요청하지 않는다",
        arguments: [
            DomainError.providerNotConfigured(provider: .google), .providerCancelled,
            .providerFailed(provider: .google, diagnostic: "missing-id-token"),
        ]
    )
    func providerFailureSkipsServer(error: DomainError) async throws {
        let stub = HTTPStub { _ in Self.completed }

        let result = try await signIn(stub, identity: FakeProviderIdentity(.failure(error))).signIn(with: .google)

        #expect(result.failure == error)
        #expect(stub.requests.isEmpty)
    }

    @Test("토큰을 저장하지 못하면 회원을 공개하지 않고 저장 실패로 종료를 요청한다")
    func writeFailureRequestsTermination() async throws {
        storage.setWriteSucceeds(false)
        let stub = HTTPStub { _ in Self.completed }

        let result = try await signIn(stub).signIn(with: .kakao)

        #expect(result.failure == .unknown)
        #expect(await gate.state == .guest(notice: .reauthenticationRequired))
        var requests = gate.terminationRequests.makeAsyncIterator()
        #expect(await requests.next()?.notice == .tokenPersistenceFailed)
        #expect(vault.refreshTokenForServerLogout() == "refresh-1")
    }

    @Test("제공자 화면을 보는 사이 종료가 시작되면 서버에 요청하지 않는다")
    func barrierDuringProviderSkipsServer() async throws {
        let gate = gate
        let identity = FakeProviderIdentity { await gate.closeBarrier() }
        let stub = HTTPStub { _ in Self.completed }

        let result = try await signIn(stub, identity: identity).signIn(with: .google)

        #expect(result.failure == .unauthorized)
        #expect(stub.requests.isEmpty)
        #expect(storage.item == .absent)
    }

    @Test("서버 응답을 기다리는 사이 종료가 시작되면 늦은 토큰을 저장하지 않는다")
    func barrierDuringServerDropsLateResult() async throws {
        let latch = Latch()
        let stub = HTTPStub { _ in
            await latch.wait()
            return Self.completed
        }
        let signIn = signIn(stub)
        let pending = Task { try await signIn.signIn(with: .google) }
        #expect(await waitUntil { stub.requests.count == 1 })

        let gate = gate
        let closing = Task { await gate.closeBarrier() }
        // 장벽이 닫힌 뒤에 응답을 풀어야 늦은 결과를 확인합니다. 닫기는 작업이 끝나기를 기다리므로 따로 돌립니다.
        while await gate.begin() != nil {
            await Task.yield()
        }
        latch.open()
        await closing.value

        #expect(try await pending.value.failure == .unauthorized)
        #expect(storage.item == .absent)
        #expect(await gate.state == .pending)
    }

    @Test("서버 응답을 기다리는 사이 종료가 시작되면 늦은 가입 대기를 공개하지 않는다")
    func barrierDuringServerDropsLatePending() async throws {
        let latch = Latch()
        let stub = HTTPStub { _ in
            await latch.wait()
            return Self.consentRequired
        }
        let signIn = signIn(stub)
        let pending = Task { try await signIn.signIn(with: .google) }
        #expect(await waitUntil { stub.requests.count == 1 })

        let gate = gate
        let closing = Task { await gate.closeBarrier() }
        while await gate.begin() != nil {
            await Task.yield()
        }
        latch.open()
        await closing.value

        #expect(try await pending.value.failure == .unauthorized)
        #expect(signIn.pendingSignup == nil)
        #expect(await gate.state == .pending)
    }

    @Test("진행 중인 로그인이 있으면 새 로그인을 시작하지 않고 앞의 가입 대기를 지우지 않는다")
    func concurrentSignInRefused() async throws {
        let latch = Latch()
        let stub = HTTPStub { _ in
            await latch.wait()
            return Self.consentRequired
        }
        let identity = FakeProviderIdentity()
        let signIn = signIn(stub, identity: identity)
        let first = Task { try await signIn.signIn(with: .google) }
        #expect(await waitUntil { stub.requests.count == 1 })

        let second = try await signIn.signIn(with: .kakao)
        latch.open()

        #expect(second.failure == .providerCancelled)
        #expect(identity.providers == [.google])
        #expect(try await first.value.get() == .consentRequired(try #require(signIn.pendingSignup)))
    }

    @Test("종료 정리 중에는 로그인을 시작하지 않는다")
    func closedBarrierBlocksSignIn() async throws {
        await gate.closeBarrier()
        let identity = FakeProviderIdentity()
        let stub = HTTPStub { _ in Self.completed }

        let result = try await signIn(stub, identity: identity).signIn(with: .google)

        #expect(result.failure == .unauthorized)
        #expect(identity.providers.isEmpty)
    }

    // MARK: Apple

    static let appleCredential = ProviderCredential.apple(
        identityToken: "apple-token",
        nonce: AppleNonce(raw: "raw-nonce"),
        authorizationCode: "apple-code",
        userID: "apple-user"
    )

    @Test("Apple로 로그인하면 identityToken, 해시 전 nonce와 인가 코드를 apple 경로로 보내고 Apple 세션임을 남긴다")
    func appleSendsNonceAndCode() async throws {
        let stub = HTTPStub { _ in Self.completed }

        let outcome = try await signIn(stub, identity: FakeProviderIdentity(.success(Self.appleCredential)))
            .signIn(with: .apple).get()

        #expect(outcome == .member)
        #expect(stub.requests.map { $0.url?.path() } == ["/api/v1/auth/social/apple"])
        let body = try #require(stub.requests.first?.httpBody)
        #expect(
            try JSONSerialization.jsonObject(with: body) as? [String: String]
                == ["idToken": "apple-token", "nonce": "raw-nonce", "authorizationCode": "apple-code"]
        )
        #expect(appleSignIns.userID == "apple-user")
        #expect(await gate.state == .member)
    }

    @Test("Apple 서버 응답을 기다리는 사이 종료가 시작되면 늦은 결과가 Apple 세션 표시를 남기지 않는다")
    func barrierDuringAppleServerLeavesNoRecord() async throws {
        let latch = Latch()
        let stub = HTTPStub { _ in
            await latch.wait()
            return Self.completed
        }
        let signIn = signIn(stub, identity: FakeProviderIdentity(.success(Self.appleCredential)))
        let pending = Task { try await signIn.signIn(with: .apple) }
        #expect(await waitUntil { stub.requests.count == 1 })

        let gate = gate
        let closing = Task { await gate.closeBarrier() }
        while await gate.begin() != nil {
            await Task.yield()
        }
        latch.open()
        await closing.value

        #expect(try await pending.value.failure == .unauthorized)
        #expect(appleSignIns.userID == nil)
    }

    @Test("다른 제공자로 로그인하면 남아 있던 Apple 세션 표시를 지운다")
    func otherProviderClearsAppleRecord() async throws {
        appleSignIns.record(appleUserID: "stale-user")
        let stub = HTTPStub { _ in Self.completed }

        _ = try await signIn(stub).signIn(with: .google).get()

        #expect(appleSignIns.userID == nil)
    }

    @Test(
        "Apple 로그인의 400(nonce 누락)과 401(토큰이나 nonce 불일치)은 토큰과 Apple 세션 표시를 남기지 않고 그대로 돌려준다",
        arguments: [
            (
                HTTPStub.Response.json(#"{"code":"BAD_REQUEST"}"#, status: 400),
                DomainError.server(
                    status: 400,
                    code: "BAD_REQUEST",
                    requestId: nil
                )
            ),
            (HTTPStub.Response.json(#"{"code":"UNAUTHORIZED"}"#, status: 401), DomainError.unauthorized),
        ]
    )
    func appleServerRejection(response: HTTPStub.Response, expected: DomainError) async throws {
        let stub = HTTPStub { _ in response }

        let result = try await signIn(stub, identity: FakeProviderIdentity(.success(Self.appleCredential)))
            .signIn(with: .apple)

        #expect(result.failure == expected)
        #expect(storage.item == .absent)
        #expect(appleSignIns.userID == nil)
        #expect(await gate.state == .guest(notice: .reauthenticationRequired))
    }
}
