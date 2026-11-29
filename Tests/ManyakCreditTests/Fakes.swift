import Foundation
import ManyakCommon
import ManyakNetwork
import ManyakTesting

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

func makeClient(_ stub: HTTPStub) -> HTTPClient {
    HTTPClient(
        configuration: HTTPConfiguration(
            baseURL: URL(string: "https://dev-api.manyak.app/api/v1/") ?? URL(filePath: "/"),
            appVersion: "1.0.0"
        ),
        session: stub.session,
        deviceIds: FakeDeviceIds(),
        sessionIds: FakeSessionIds()
    )
}

func makeAuthorizedClient(_ stub: HTTPStub) -> AuthorizedHTTPClient {
    AuthorizedHTTPClient(client: makeClient(stub), tokens: FakeAccessTokens())
}

extension Result {
    var failure: Failure? {
        if case .failure(let error) = self { return error }
        return nil
    }
}
