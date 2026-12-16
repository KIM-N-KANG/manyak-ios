import Foundation
import ManyakAnalytics
import ManyakCommon
import ManyakNetwork
import ManyakTesting
import Observation
import Synchronization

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

func makeOptionalAuthClient(_ stub: HTTPStub, isGuest: Bool) -> OptionalAuthHTTPClient {
    OptionalAuthHTTPClient(
        client: makeClient(stub),
        authorized: makeAuthorizedClient(stub),
        isGuest: { isGuest }
    )
}

/// 테스트마다 다른 이름의 suite를 씁니다.
func makeSuites() -> UserDefaultsSuites {
    let id = UUID().uuidString
    guard let suites = UserDefaultsSuites(deviceSuiteName: "test.device.\(id)", memberSuiteName: "test.member.\(id)")
    else { preconditionFailure("UserDefaults suite를 열지 못했습니다.") }
    return suites
}

func meBody(
    nickname: String = "이야기꾼",
    balance: Int = 1_200,
    attendedToday: Bool = false,
    linked: [String] = ["google"]
) -> String {
    let providers = linked.map { "\"\($0)\"" }.joined(separator: ",")
    return """
        {"id":"0b8e9d1c-0000-4000-8000-000000000001","nickname":"\(nickname)",
         "profileImageUrl":"https://cdn.manyak.app/profile/storyteller.png","profileThumbnailBase64":"AAEC",
         "status":"ACTIVE","creditBalance":\(balance),"attendedToday":\(attendedToday),
         "linkedProviders":[\(providers)]}
        """
}

/// 응답 순서를 테스트가 정합니다. 요청은 들어온 순서(1부터)의 문을 받고 그 문이 열릴 때까지 기다립니다.
final class ResponseGates: Sendable {
    private let opened = Mutex<Set<Int>>([])
    private let arrived = Mutex(0)

    var arrivals: Int { arrived.withLock { $0 } }

    func open(_ index: Int) {
        opened.withLock { _ = $0.insert(index) }
    }

    func wait() async throws -> Int {
        let index = arrived.withLock {
            $0 += 1
            return $0
        }
        while !opened.withLock({ $0.contains(index) }) {
            try await Task.sleep(for: .milliseconds(1))
        }
        return index
    }
}

@MainActor
@Observable
final class StubPolicy: CreditPolicyAccess {
    var policy: CreditPolicy?

    init(_ policy: CreditPolicy?) {
        self.policy = policy
    }
}

extension CreditPolicy {
    static let sample = CreditPolicy(
        signupReward: 3_000,
        inviteReward: 2_000,
        inviteMonthlyCap: 10,
        attendanceReward: 700,
        storyCreationCost: 100,
        chatImageCost: 0
    )
}

final class AnalyticsLog: AnalyticsTracking {
    private let tracked = Mutex<[AnalyticsEvent]>([])

    var names: [String] {
        tracked.withLock { $0.map(\.name) }
    }

    func track(_ event: AnalyticsEvent) {
        tracked.withLock { $0.append(event) }
    }
}

/// 화면을 보는 동안 바뀌는 회원 여부입니다.
@MainActor
@Observable
final class MemberFlag {
    var isMember = false
}
