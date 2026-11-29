import Foundation
import ManyakCommon
import ManyakNetwork
import ManyakTesting
import Testing

@testable import ManyakHome

@Suite("스토리 목록 요청")
struct StoryListAPITests {
    @Test("인기 오리지널은 토큰 없이 오리지널 채팅순 첫 페이지만 읽는다")
    func popularOriginalsFirstPage() async throws {
        let stub = HTTPStub { request in
            let components = request.url.flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) }
            #expect(components?.path == "/api/v1/stories")
            #expect(
                Set(components?.queryItems ?? []) == [
                    URLQueryItem(name: "filter", value: "original"), URLQueryItem(name: "sort", value: "chats"),
                ]
            )
            #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
            return .json(#"{"items":[{"id":"s1","title":"제목"}],"nextCursor":"next"}"#)
        }
        let client = HTTPClient(
            configuration: HTTPConfiguration(
                baseURL: URL(string: "https://dev-api.manyak.app/api/v1/") ?? URL(filePath: "/"),
                appVersion: "1.0.0"
            ),
            session: stub.session,
            deviceIds: StubDeviceIds(),
            sessionIds: StubSessionIds()
        )
        let api = StoryListAPI(
            client: client,
            authorizedClient: AuthorizedHTTPClient(client: client, tokens: NoTokens())
        )
        let result = try await api.popularOriginals()
        #expect(try result.get().map(\.id) == ["s1"])
        #expect(stub.requests.count == 1)
    }
}

private struct StubDeviceIds: DeviceIdAccess {
    func deviceId() async -> String? { "device-1" }
}

private struct StubSessionIds: SessionIdAccess {
    func currentSessionId() -> Int64? { nil }
}

private struct NoTokens: AccessTokenProvider {
    func accessToken() async throws(CancellationError) -> DomainResult<AccessToken> { .failure(.unauthorized) }

    func accessToken(
        afterUnauthorized rejected: AccessToken
    ) async throws(CancellationError) -> DomainResult<AccessToken> { .failure(.unauthorized) }
}
