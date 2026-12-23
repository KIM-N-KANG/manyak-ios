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
        let api = makeAPI(stub, isGuest: false)
        let result = try await api.popularOriginals()
        #expect(try result.get().map(\.id) == ["s1"])
        #expect(stub.requests.count == 1)
    }

    @Test("홈과 검색은 게스트면 토큰 없이 보내고 회원이면 토큰을 얻어야만 보낸다")
    func homeAndSearchForGuestAndMember() async throws {
        let stub = HTTPStub { _ in .json(#"{"sections":[],"items":[],"nextCursor":null}"#) }

        let guest = makeAPI(stub, isGuest: true)
        _ = try await guest.homeSections().get()
        _ = try await guest.searchPage(query: "시계공", after: nil).get()
        #expect(stub.requests.map { $0.value(forHTTPHeaderField: "Authorization") } == [nil, nil])

        // 회원의 요청이 토큰 없이 나가면 차단한 작성자의 스토리가 섞여 옵니다.
        let member = makeAPI(stub, isGuest: false)
        let home = try await member.homeSections()
        let search = try await member.searchPage(query: "시계공", after: nil)
        #expect(throws: DomainError.unauthorized) { try home.get() }
        #expect(throws: DomainError.unauthorized) { try search.get() }
        #expect(stub.requests.count == 2)
    }

    @Test("탐색은 게스트면 토큰 없이 보내고 회원이면 토큰을 얻어야만 보낸다")
    func exploreForGuestAndMember() async throws {
        let stub = HTTPStub { _ in .json(#"{"items":[{"id":"s1","title":"제목"}],"nextCursor":null}"#) }

        #expect(try await makeAPI(stub, isGuest: true).explorePage(after: nil).get().items.map(\.id) == ["s1"])
        #expect(stub.requests.map { $0.value(forHTTPHeaderField: "Authorization") } == [nil])

        let member = try await makeAPI(stub, isGuest: false).explorePage(after: nil)
        #expect(throws: DomainError.unauthorized) { try member.get() }
        #expect(stub.requests.count == 1)
    }
}

/// 회원의 토큰은 얻지 못하는 상태로 둡니다.
private func makeAPI(_ stub: HTTPStub, isGuest: Bool) -> StoryListAPI {
    let client = HTTPClient(
        configuration: HTTPConfiguration(
            baseURL: URL(string: "https://dev-api.manyak.app/api/v1/") ?? URL(filePath: "/"),
            appVersion: "1.0.0"
        ),
        session: stub.session,
        deviceIds: StubDeviceIds(),
        sessionIds: StubSessionIds()
    )
    let authorized = AuthorizedHTTPClient(client: client, tokens: NoTokens())
    return StoryListAPI(
        client: client,
        optionalAuthClient: OptionalAuthHTTPClient(client: client, authorized: authorized, isGuest: { isGuest })
    )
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
