import Foundation
import ManyakCommon
import ManyakNetwork
import ManyakTesting
import Synchronization

/// 차례대로 돌려줄 응답 상태입니다.
final class Statuses: Sendable {
    private let queue: Mutex<[Int]>

    init(_ statuses: [Int]) {
        queue = Mutex(statuses)
    }

    func next() -> Int {
        queue.withLock { $0.isEmpty ? 500 : $0.removeFirst() }
    }
}

struct FakeDeviceIds: DeviceIdAccess {
    func deviceId() async -> String? {
        "device-1"
    }
}

struct FakeSessionIds: SessionIdAccess {
    func currentSessionId() -> Int64? {
        nil
    }
}

struct FakeAccessTokens: AccessTokenProvider {
    func accessToken() async throws(CancellationError) -> DomainResult<AccessToken> {
        .success(AccessToken(value: "access-1", generation: 1))
    }

    func accessToken(
        afterUnauthorized rejected: AccessToken
    ) async throws(CancellationError) -> DomainResult<AccessToken> {
        .failure(.unauthorized)
    }
}

func makeAuthorizedClient(_ stub: HTTPStub) -> AuthorizedHTTPClient {
    AuthorizedHTTPClient(
        client: HTTPClient(
            configuration: HTTPConfiguration(
                baseURL: URL(string: "https://dev-api.manyak.app/api/v1/") ?? URL(filePath: "/"),
                appVersion: "1.0.0"
            ),
            session: stub.session,
            deviceIds: FakeDeviceIds(),
            sessionIds: FakeSessionIds()
        ),
        tokens: FakeAccessTokens()
    )
}
