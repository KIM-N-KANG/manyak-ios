import Foundation
import ManyakCommon
import ManyakNetwork
import ManyakTesting
import Testing

@Suite("최소 버전보다 낮은 앱의 426 응답")
struct UpdateRequiredTests {
    private let rejection = #"{"status":426,"code":"APP_UPDATE_REQUIRED","details":[]}"#

    private func client(_ stub: HTTPStub, reporting flag: Flag) -> HTTPClient {
        HTTPClient(
            configuration: testConfiguration,
            session: stub.session,
            deviceIds: FakeDeviceIds(),
            sessionIds: FakeSessionIds(value: nil),
            onUpdateRequired: { flag.set() }
        )
    }

    @Test("426을 알리고 요청은 서버 오류로 끝낸다")
    func reportsUnauthenticatedRejection() async throws {
        let stub = HTTPStub { [rejection] _ in .json(rejection, status: 426) }
        let flag = Flag()

        let result = try await client(stub, reporting: flag).send(HTTPRequest(.get, "stories/home"))

        #expect(flag.isSet)
        #expect(result.failure == .server(status: 426, code: "APP_UPDATE_REQUIRED", requestId: nil))
    }

    @Test("인증 요청의 426은 토큰을 다시 받지 않고 재전송하지 않는다")
    func doesNotRefreshTokenOnRejection() async throws {
        let stub = HTTPStub { [rejection] _ in .json(rejection, status: 426) }
        let flag = Flag()
        let tokens = FakeAccessTokenProvider()

        let result = try await AuthorizedHTTPClient(client: client(stub, reporting: flag), tokens: tokens)
            .send(HTTPRequest(.get, "users/me"))

        #expect(flag.isSet)
        #expect(result.failure == .server(status: 426, code: "APP_UPDATE_REQUIRED", requestId: nil))
        #expect(tokens.rejected.isEmpty)
        #expect(stub.requests.count == 1)
    }

    @Test("흘려 받는 요청의 426도 알린다")
    func reportsStreamRejection() async throws {
        let stub = HTTPStub { [rejection] _ in .json(rejection, status: 426) }
        let flag = Flag()

        let result = try await client(stub, reporting: flag).stream(HTTPRequest(.post, "chats/a/messages"))

        #expect(flag.isSet)
        #expect(result.failure == .server(status: 426, code: "APP_UPDATE_REQUIRED", requestId: nil))
    }

    @Test("다른 오류 상태는 알리지 않는다", arguments: [400, 401, 403, 500])
    func ignoresOtherStatuses(status: Int) async throws {
        let stub = HTTPStub { _ in .json(#"{"code":"X"}"#, status: status) }
        let flag = Flag()

        _ = try await client(stub, reporting: flag).send(HTTPRequest(.get, "stories/home"))

        #expect(!flag.isSet)
    }
}
