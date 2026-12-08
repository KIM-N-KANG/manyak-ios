import Foundation
import ManyakAuth
import ManyakCommon
import ManyakTesting
import Synchronization
import Testing

@testable import ManyakMy

/// 제공자별 증명을 정해 돌려주는 대역입니다. 요청한 제공자를 차례로 기록합니다.
final class StubIdentity: ProviderIdentity {
    private let tokens: [AuthProvider: DomainResult<ProviderCredential>]
    private let requested = Mutex<[AuthProvider]>([])

    init(_ tokens: [AuthProvider: DomainResult<ProviderCredential>]) {
        self.tokens = tokens
    }

    var providers: [AuthProvider] { requested.withLock { $0 } }

    func credential(for provider: AuthProvider) async -> DomainResult<ProviderCredential> {
        requested.withLock { $0.append(provider) }
        return tokens[provider] ?? .failure(.providerCancelled)
    }
}

@Suite("계정 연동 요청")
struct AccountLinkerTests {
    private func makeLinker(_ stub: HTTPStub, identity: StubIdentity) -> AccountLinker {
        AccountLinker(api: AccountLinkAPI(client: makeAuthorizedClient(stub)), identity: identity)
    }

    @Test("현재 제공자로 재인증하면 대문자 제공자와 토큰을 보내고 받은 코드를 헤더에 실어 소문자 경로로 연동한다")
    func reauthenticatesThenLinks() async throws {
        let stub = HTTPStub { request in
            request.url?.path().hasSuffix("/auth/links/reauth") == true
                ? .json(#"{"linkCode":"code-1","expiresAt":"2026-11-30T00:05:00Z"}"#, status: 201)
                : HTTPStub.Response(status: 201)
        }
        let identity = StubIdentity([
            .google: .success(.idToken("google-token")), .kakao: .success(.idToken("kakao-token")),
        ])

        try await makeLinker(stub, identity: identity).link(current: .google, target: .kakao).get()

        #expect(identity.providers == [.google, .kakao])
        #expect(stub.requests.count == 2)
        let reauth = try #require(stub.requests.first)
        #expect(reauth.url?.path() == "/api/v1/auth/links/reauth")
        let reauthBody = try #require(reauth.httpBody)
        #expect(
            try JSONSerialization.jsonObject(with: reauthBody) as? [String: String]
                == ["provider": "GOOGLE", "idToken": "google-token"]
        )
        let link = try #require(stub.requests.last)
        #expect(link.url?.path() == "/api/v1/auth/links/kakao")
        #expect(link.value(forHTTPHeaderField: "X-Manyak-Link-Code") == "code-1")
        let linkBody = try #require(link.httpBody)
        #expect(try JSONSerialization.jsonObject(with: linkBody) as? [String: String] == ["idToken": "kakao-token"])
    }

    @Test("현재 제공자 화면을 닫으면 요청하지 않고 취소를 돌려준다")
    func cancelledReauthSendsNothing() async throws {
        let stub = HTTPStub { _ in HTTPStub.Response(status: 201) }
        let identity = StubIdentity([.google: .failure(.providerCancelled)])

        let result = try await makeLinker(stub, identity: identity).link(current: .google, target: .kakao)

        guard case .failure(.providerCancelled) = result else {
            Issue.record("취소가 아닙니다: \(result)")
            return
        }
        #expect(stub.requests.isEmpty)
        #expect(identity.providers == [.google])
    }

    @Test("연동의 403은 정지로 바꾸지 않고 서버 오류로, 409는 사유 코드를 그대로 돌려준다")
    func mapsLinkFailures() async throws {
        let statuses = Mutex([(403, "REAUTH_FAILED"), (409, "PROVIDER_ALREADY_LINKED")])
        let stub = HTTPStub { _ in
            let (status, code) = statuses.withLock { $0.removeFirst() }
            return .json(#"{"status":\#(status),"code":"\#(code)"}"#, status: status)
        }
        let identity = StubIdentity([
            .google: .success(.idToken("google-token")), .kakao: .success(.idToken("kakao-token")),
        ])
        let linker = makeLinker(stub, identity: identity)

        let first = try await linker.link(current: .google, target: .kakao)
        guard case .failure(let reauthError) = first else {
            Issue.record("성공하면 안 됩니다")
            return
        }
        #expect(AccountLinkFailure(reauthError) == .failed(reauthError))
        #expect(reauthError != .accountSuspended)

        let stubLink = HTTPStub { request in
            request.url?.path().hasSuffix("/reauth") == true
                ? .json(#"{"linkCode":"code-1","expiresAt":"2026-11-30T00:05:00Z"}"#, status: 201)
                : .json(#"{"status":409,"code":"SOCIAL_ACCOUNT_LINKED_TO_OTHER_USER"}"#, status: 409)
        }
        let second = try await makeLinker(stubLink, identity: identity).link(current: .google, target: .kakao)
        guard case .failure(let linkError) = second else {
            Issue.record("성공하면 안 됩니다")
            return
        }
        #expect(AccountLinkFailure(linkError) == .linkedToOtherUser)
    }

    private static let apple = ProviderCredential.apple(
        identityToken: "apple-token",
        nonce: AppleNonce(raw: "raw-nonce"),
        authorizationCode: "apple-code",
        userID: "apple-user"
    )

    @Test("Apple로 재인증하면 대문자 제공자와 원문 nonce를 보내고 인가 코드와 사용자 식별자는 싣지 않는다")
    func appleReauthenticationSendsNonce() async throws {
        let stub = HTTPStub { request in
            request.url?.path().hasSuffix("/auth/links/reauth") == true
                ? .json(#"{"linkCode":"code-1","expiresAt":"2026-11-30T00:05:00Z"}"#, status: 201)
                : HTTPStub.Response(status: 201)
        }
        let identity = StubIdentity([.apple: .success(Self.apple), .google: .success(.idToken("google-token"))])

        try await makeLinker(stub, identity: identity).link(current: .apple, target: .google).get()

        let reauthBody = try #require(stub.requests.first?.httpBody)
        #expect(
            try JSONSerialization.jsonObject(with: reauthBody) as? [String: String]
                == ["provider": "APPLE", "idToken": "apple-token", "nonce": "raw-nonce"]
        )
        let linkBody = try #require(stub.requests.last?.httpBody)
        #expect(try JSONSerialization.jsonObject(with: linkBody) as? [String: String] == ["idToken": "google-token"])
    }

    @Test("Apple을 연동하면 소문자 경로에 identityToken, 원문 nonce와 인가 코드를 보낸다")
    func linksAppleWithNonceAndCode() async throws {
        let stub = HTTPStub { request in
            request.url?.path().hasSuffix("/auth/links/reauth") == true
                ? .json(#"{"linkCode":"code-1","expiresAt":"2026-11-30T00:05:00Z"}"#, status: 201)
                : HTTPStub.Response(status: 201)
        }
        let identity = StubIdentity([.kakao: .success(.idToken("kakao-token")), .apple: .success(Self.apple)])

        try await makeLinker(stub, identity: identity).link(current: .kakao, target: .apple).get()

        #expect(identity.providers == [.kakao, .apple])
        let link = try #require(stub.requests.last)
        #expect(link.url?.path() == "/api/v1/auth/links/apple")
        #expect(link.value(forHTTPHeaderField: "X-Manyak-Link-Code") == "code-1")
        let linkBody = try #require(link.httpBody)
        #expect(
            try JSONSerialization.jsonObject(with: linkBody) as? [String: String]
                == ["idToken": "apple-token", "nonce": "raw-nonce", "authorizationCode": "apple-code"]
        )
    }
}
