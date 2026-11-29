import Foundation
import ManyakCommon
import ManyakNetwork
import ManyakTesting
import Synchronization

@testable import ManyakLegal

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

/// 언제나 같은 토큰을 주는 대역입니다. 401 뒤 재발급은 거절합니다.
struct FakeTokens: AccessTokenProvider {
    func accessToken() async throws(CancellationError) -> DomainResult<AccessToken> {
        .success(AccessToken(value: "access-1", generation: 0))
    }

    func accessToken(
        afterUnauthorized rejected: AccessToken
    ) async throws(CancellationError) -> DomainResult<AccessToken> {
        .failure(.unauthorized)
    }
}

final class StubHolder: Sendable {
    private let stubs = Mutex<[HTTPStub]>([])

    func hold(_ stub: HTTPStub) {
        stubs.withLock { $0.append(stub) }
    }
}

func makeAuthorizedClient(_ stub: HTTPStub) -> AuthorizedHTTPClient {
    let client = HTTPClient(
        configuration: HTTPConfiguration(
            baseURL: URL(string: "https://dev-api.manyak.app/api/v1/") ?? URL(filePath: "/"),
            appVersion: "1.0.0"
        ),
        session: stub.session,
        deviceIds: FakeDeviceIds(),
        sessionIds: FakeSessionIds()
    )
    return AuthorizedHTTPClient(client: client, tokens: FakeTokens())
}

extension Result {
    var failure: Failure? {
        if case .failure(let error) = self { return error }
        return nil
    }
}
