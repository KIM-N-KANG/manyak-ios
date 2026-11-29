import Foundation
import ManyakAuth
import ManyakCommon
import ManyakTesting
import Synchronization
import Testing

@testable import ManyakMy

/// 제공자별 ID 토큰을 정해 돌려주는 대역입니다. 요청한 제공자를 차례로 기록합니다.
final class StubIdentity: ProviderIdentity {
    private let tokens: [AuthProvider: DomainResult<String>]
    private let requested = Mutex<[AuthProvider]>([])

    init(_ tokens: [AuthProvider: DomainResult<String>]) {
        self.tokens = tokens
    }

    var providers: [AuthProvider] { requested.withLock { $0 } }

    func idToken(for provider: AuthProvider) async -> DomainResult<String> {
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
        let identity = StubIdentity([.google: .success("google-token"), .kakao: .success("kakao-token")])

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
        let identity = StubIdentity([.google: .success("google-token"), .kakao: .success("kakao-token")])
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
}
