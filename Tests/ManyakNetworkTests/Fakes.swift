import Foundation
import ManyakCommon
import ManyakNetwork
import ManyakTesting
import Synchronization

struct FakeDeviceIds: DeviceIdAccess {
    var value: String? = "device-1"

    func deviceId() async -> String? {
        value
    }
}

struct FakeSessionIds: SessionIdAccess {
    var value: Int64?

    func currentSessionId() -> Int64? {
        value
    }
}

/// 정한 순서대로 토큰 결과를 돌려주고 받은 호출을 기록합니다.
final class FakeAccessTokenProvider: AccessTokenProvider {
    private let current: DomainResult<AccessToken>
    private let afterUnauthorized: DomainResult<AccessToken>
    private let rejectedTokens = Mutex<[AccessToken]>([])

    init(
        current: DomainResult<AccessToken> = .success(AccessToken(value: "access-1", generation: 1)),
        afterUnauthorized: DomainResult<AccessToken> = .success(AccessToken(value: "access-2", generation: 1))
    ) {
        self.current = current
        self.afterUnauthorized = afterUnauthorized
    }

    var rejected: [AccessToken] {
        rejectedTokens.withLock { $0 }
    }

    func accessToken() async throws(CancellationError) -> DomainResult<AccessToken> {
        current
    }

    func accessToken(
        afterUnauthorized rejected: AccessToken
    ) async throws(CancellationError) -> DomainResult<AccessToken> {
        rejectedTokens.withLock { $0.append(rejected) }
        return afterUnauthorized
    }
}

let testConfiguration = HTTPConfiguration(
    baseURL: URL(string: "https://dev-api.manyak.app/api/v1/") ?? URL(filePath: "/"),
    appVersion: "1.0.0"
)

func makeClient(
    _ stub: HTTPStub,
    deviceIds: FakeDeviceIds = FakeDeviceIds(),
    sessionIds: FakeSessionIds = FakeSessionIds(value: 1_764_000_000_000)
) -> HTTPClient {
    HTTPClient(configuration: testConfiguration, session: stub.session, deviceIds: deviceIds, sessionIds: sessionIds)
}

struct Item: Codable, Equatable, Sendable {
    var id: String
    var createdAt: Date
}

final class Flag: Sendable {
    private let value = Mutex(false)

    var isSet: Bool {
        value.withLock { $0 }
    }

    func set() {
        value.withLock { $0 = true }
    }
}
