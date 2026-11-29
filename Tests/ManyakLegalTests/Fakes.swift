import Foundation
import ManyakAnalytics
import ManyakAuth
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

/// 테스트가 값을 직접 보내는 흐름입니다. 처음 값을 바로 넣습니다.
final class Feed<Value: Sendable>: Sendable {
    let values: AsyncStream<Value>
    private let continuation: AsyncStream<Value>.Continuation

    init(_ initial: Value) {
        (values, continuation) = AsyncStream.makeStream(of: Value.self)
        continuation.yield(initial)
    }

    func send(_ value: Value) {
        continuation.yield(value)
    }
}

/// 테스트가 끝낼 때까지 요청을 붙잡아 두는 대역입니다. 받은 요청을 순서대로 기록합니다.
final class Pending<Request: Sendable, Response: Sendable>: Sendable {
    private struct Box {
        var requests: [Request] = []
        var waiters: [CheckedContinuation<Response, Never>] = []
    }

    private let box = Mutex(Box())

    var requests: [Request] {
        box.withLock { $0.requests }
    }

    var waitingCount: Int {
        box.withLock { $0.waiters.count }
    }

    func wait(_ request: Request) async -> Response {
        await withCheckedContinuation { continuation in
            box.withLock { box in
                box.requests.append(request)
                box.waiters.append(continuation)
            }
        }
    }

    /// 가장 먼저 기다린 요청을 `response`로 끝냅니다.
    func finish(_ response: Response) {
        let waiter = box.withLock { $0.waiters.isEmpty ? nil : $0.waiters.removeFirst() }
        waiter?.resume(returning: response)
    }
}

final class FakeRecords: ConsentRecords {
    let fetches = Pending<Void, DomainResult<ConsentStatus>>()
    let records = Pending<[RequiredConsent], DomainResult<ConsentStatus>>()

    func fetch() async throws(CancellationError) -> DomainResult<ConsentStatus> {
        await fetches.wait(())
    }

    func record(_ consents: [RequiredConsent]) async throws(CancellationError) -> DomainResult<ConsentStatus> {
        await records.wait(consents)
    }
}

final class FakeSignups: SignupConsenting {
    let feed = Feed<PendingSignup?>(nil)
    let completions = Pending<[RequiredConsent], DomainResult<Void>>()
    private let current = Mutex<PendingSignup?>(nil)
    private let cancels = Mutex(0)

    var cancelCount: Int {
        cancels.withLock { $0 }
    }

    var pendingSignup: PendingSignup? {
        current.withLock { $0 }
    }

    func publish(_ signup: PendingSignup?) {
        current.withLock { $0 = signup }
        feed.send(signup)
    }

    func pendingSignups() -> AsyncStream<PendingSignup?> {
        feed.values
    }

    func completeSignup(consenting consents: [RequiredConsent]) async throws(CancellationError) -> DomainResult<Void> {
        await completions.wait(consents)
    }

    func cancelSignup() {
        cancels.withLock { $0 += 1 }
        publish(nil)
    }
}

final class Counter: Sendable {
    private let count = Mutex(0)

    var value: Int {
        count.withLock { $0 }
    }

    func increment() {
        count.withLock { $0 += 1 }
    }
}

final class AnalyticsLog: AnalyticsTracking {
    private let tracked = Mutex<[AnalyticsEvent]>([])

    var events: [AnalyticsEvent] {
        tracked.withLock { $0 }
    }

    func track(_ event: AnalyticsEvent) {
        tracked.withLock { $0.append(event) }
    }
}

extension Result {
    var failure: Failure? {
        if case .failure(let error) = self { return error }
        return nil
    }
}
