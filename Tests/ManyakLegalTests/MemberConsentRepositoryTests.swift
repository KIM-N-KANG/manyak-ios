import Foundation
import ManyakAuth
import ManyakCommon
import ManyakTesting
import Testing

@testable import ManyakLegal

@Suite("회원 동의 조회와 기록")
struct MemberConsentRepositoryTests {
    private let gate = SessionGate(clock: ManualClock())
    /// 대역이 해제되면 세션이 무효가 되므로 테스트가 끝날 때까지 잡아 둡니다.
    private let stubs = StubHolder()

    private static func body(terms: Bool, privacy: Bool, age14: Bool) -> HTTPStub.Response {
        .json(
            #"{"terms":{"requiredVersion":"v1.4","needsConsent":\#(terms)},"#
                + #""privacy":{"requiredVersion":"v1.8","needsConsent":\#(privacy)},"#
                + #""age14":{"requiredVersion":"1","needsConsent":\#(age14)}}"#
        )
    }

    private func repository(_ stub: HTTPStub) -> MemberConsentRepository {
        stubs.hold(stub)
        return MemberConsentRepository(client: makeAuthorizedClient(stub), gate: gate)
    }

    private func latestSatisfaction(_ repository: MemberConsentRepository) async -> Bool? {
        var iterator = repository.satisfactions().makeAsyncIterator()
        return await iterator.next()
    }

    @Test("동의가 필요한 항목만 선언 순서로 돌려주고 남아 있으면 완료로 보지 않는다")
    func fetchReturnsRequired() async throws {
        let stub = HTTPStub { _ in Self.body(terms: false, privacy: true, age14: true) }
        let consents = repository(stub)

        let status = try await consents.fetch().get()

        #expect(
            status.required == [
                RequiredConsent(item: .age14, version: "1"), RequiredConsent(item: .privacy, version: "v1.8"),
            ]
        )
        #expect(stub.requests.first?.httpMethod == "GET")
        #expect(stub.requests.first?.url?.path() == "/api/v1/users/me/consents")
        #expect(stub.requests.first?.value(forHTTPHeaderField: "Authorization") == "Bearer access-1")
        #expect(await latestSatisfaction(consents) == false)
    }

    @Test("모든 필수 항목이 끝났으면 완료를 공개하고 회원 정리가 지운다")
    func satisfiedIsPublishedAndCleared() async throws {
        let stub = HTTPStub { _ in Self.body(terms: false, privacy: false, age14: false) }
        let consents = repository(stub)

        #expect(try await consents.fetch().get().isSatisfied)
        #expect(await latestSatisfaction(consents) == true)

        #expect(await consents.clearUserData())
        #expect(await latestSatisfaction(consents) == false)
    }

    @Test(
        "항목이 빠졌거나 버전이 비었으면 해석 실패이고 완료로 보지 않는다",
        arguments: [
            #"{"terms":{"requiredVersion":"v1.4","needsConsent":false},"privacy":{"requiredVersion":"v1.8","needsConsent":false}}"#,
            #"{"terms":{"requiredVersion":"","needsConsent":false},"privacy":{"requiredVersion":"v1.8","needsConsent":false},"age14":{"requiredVersion":"1","needsConsent":false}}"#,
            #"{"terms":{"requiredVersion":"v1.4"},"privacy":{"requiredVersion":"v1.8","needsConsent":false},"age14":{"requiredVersion":"1","needsConsent":false}}"#,
        ]
    )
    func incompleteResponseIsSerialization(body: String) async throws {
        let stub = HTTPStub { _ in .json(body) }
        let consents = repository(stub)

        #expect(try await consents.fetch().failure == .serialization)
        #expect(await latestSatisfaction(consents) == false)
    }

    @Test("기록은 동의한 항목의 버전만 보낸다")
    func recordSendsAcceptedVersions() async throws {
        let stub = HTTPStub { _ in Self.body(terms: false, privacy: false, age14: false) }
        let consents = repository(stub)

        let status = try await consents.record([RequiredConsent(item: .privacy, version: "v1.8")]).get()

        #expect(status.isSatisfied)
        let request = try #require(stub.requests.first)
        #expect(request.httpMethod == "POST")
        let body = try #require(request.httpBody)
        #expect(try JSONSerialization.jsonObject(with: body) as? [String: String] == ["privacy": "v1.8"])
    }

    @Test("403은 이용 제한, 버전 불일치는 서버 코드로 돌려준다")
    func failuresAreMapped() async throws {
        let forbidden = repository(HTTPStub { _ in .json(#"{"code":"FORBIDDEN"}"#, status: 403) })
        #expect(try await forbidden.fetch().failure == .accountSuspended)

        let mismatch = repository(HTTPStub { _ in .json(#"{"code":"CONSENT_VERSION_MISMATCH"}"#, status: 400) })
        let result = try await mismatch.record([RequiredConsent(item: .terms, version: "v1.3")])
        #expect(try #require(result.failure).isConsentVersionMismatch)
    }

    @Test("응답 전에 세션이 끝났으면 늦은 결과를 반영하지 않는다")
    func lateResponseIsDropped() async throws {
        let gate = gate
        let stub = HTTPStub { _ in
            await gate.closeBarrier()
            return Self.body(terms: false, privacy: false, age14: false)
        }
        let consents = repository(stub)

        #expect(try await consents.fetch().failure == .unauthorized)
        #expect(await latestSatisfaction(consents) == false)
    }

    @Test("종료 정리 중에는 요청하지 않는다")
    func closedBarrierSkipsRequest() async throws {
        let stub = HTTPStub { _ in Self.body(terms: false, privacy: false, age14: false) }
        let consents = repository(stub)
        await gate.closeBarrier()

        #expect(try await consents.fetch().failure == .unauthorized)
        #expect(stub.requests.isEmpty)
    }
}
