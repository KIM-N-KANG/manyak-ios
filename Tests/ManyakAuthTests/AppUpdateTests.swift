import Foundation
import ManyakCommon
import ManyakNetwork
import ManyakTesting
import Synchronization
import Testing

@testable import ManyakAuth

@Suite("마케팅 버전 해석과 비교")
struct AppVersionTests {
    @Test("빠진 자리는 0이고 자리마다 숫자로 비교한다")
    func comparesNumerically() throws {
        #expect(try #require(AppVersion("1.11.0")) > #require(AppVersion("1.2.0")))
        #expect(AppVersion("1.0") == AppVersion("1.0.0"))
        #expect(AppVersion("2") == AppVersion("2.0.0"))
        #expect(AppVersion(" 1.0.1 ")?.description == "1.0.1")
        #expect(try #require(AppVersion("0.9.9")) < #require(AppVersion("1.0.0")))
    }

    @Test(
        "형식이 아니면 버전으로 보지 않는다",
        arguments: ["", "1.0.0-beta", "1.0.0.1", "v1.0.0", "1..0", "１.０.０", "1234567890", "1.0.0 (12)", "1.", ".1"]
    )
    func rejectsInvalid(text: String) {
        #expect(AppVersion(text) == nil)
    }
}

@Suite("앱 버전 정책 조회 요청")
struct AppVersionPolicyAPITests {
    private func api(_ stub: HTTPStub) -> AppVersionPolicyAPI {
        AppVersionPolicyAPI(
            client: HTTPClient(
                configuration: HTTPConfiguration(
                    baseURL: URL(string: "https://dev-api.manyak.app/api/v1/") ?? URL(filePath: "/"),
                    appVersion: "1.0.0"
                ),
                session: stub.session,
                deviceIds: FixedDeviceId(),
                sessionIds: NoSessionId()
            )
        )
    }

    @Test("토큰 없이 iOS 정책을 공통 헤더와 함께 요청하고 값을 해석한다")
    func requestsIOSPolicy() async throws {
        let stub = HTTPStub { _ in
            .json(
                #"{"platform":"ios","minimumVersion":"1.0.0","recommendedVersion":"1.1.0","#
                    + #""storeUrl":"https://apps.apple.com/app/id0000000000"}"#
            )
        }

        let policy = try await api(stub).policy().get()

        #expect(policy.minimumVersion == AppVersion("1.0.0"))
        #expect(policy.recommendedVersion == AppVersion("1.1.0"))
        #expect(policy.storeURL?.absoluteString == "https://apps.apple.com/app/id0000000000")
        let request = try #require(stub.requests.first)
        #expect(request.httpMethod == "GET")
        #expect(request.url?.absoluteString == "https://dev-api.manyak.app/api/v1/app-version-policies/ios")
        #expect(request.value(forHTTPHeaderField: "X-Manyak-Platform") == "ios")
        #expect(request.value(forHTTPHeaderField: "X-Manyak-App-Version") == "1.0.0")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test("null은 그 단계가 없다")
    func readsNulls() async throws {
        let stub = HTTPStub { _ in
            .json(#"{"platform":"ios","minimumVersion":null,"recommendedVersion":null,"storeUrl":null}"#)
        }

        let policy = try await api(stub).policy().get()

        #expect(policy == AppVersionPolicy(minimumVersion: nil, recommendedVersion: nil, storeURL: nil))
    }

    @Test("https가 아니거나 호스트가 없는 링크는 버린다", arguments: ["http://apps.apple.com/app/id1", "https:foo", "itms-apps://x"])
    func dropsUnsafeStoreURL(url: String) async throws {
        let stub = HTTPStub { _ in .json(#"{"platform":"ios","minimumVersion":"1.0.0","storeUrl":"\#(url)"}"#) }

        let policy = try await api(stub).policy().get()

        #expect(policy.minimumVersion == AppVersion("1.0.0"))
        #expect(policy.storeURL == nil)
    }

    @Test("404와 5xx는 실패로 돌려준다", arguments: [404, 500])
    func failsOnServerError(status: Int) async throws {
        let stub = HTTPStub { _ in .json(#"{"code":"X"}"#, status: status) }

        let result = try await api(stub).policy()

        #expect(result.failure == .server(status: status, code: "X", requestId: nil))
    }
}

@Suite("업데이트 안내 판정")
@MainActor
struct AppUpdateGateTests {
    private let store = URL(string: "https://apps.apple.com/app/id0000000000")
    private let clock = ManualClock()
    private let policies = FakePolicies()
    private let dismissals = FakeDismissals()
    private let signals = AsyncStream<Void>.makeStream()

    private func gate(version: String = "1.0.0") -> AppUpdateGate {
        AppUpdateGate(
            currentVersion: version,
            policies: policies,
            dismissals: dismissals,
            clock: clock,
            updateRequired: signals.stream
        )
    }

    private func policy(minimum: String? = nil, recommended: String? = nil, hasStore: Bool = true) -> AppVersionPolicy {
        AppVersionPolicy(
            minimumVersion: minimum.flatMap(AppVersion.init),
            recommendedVersion: recommended.flatMap(AppVersion.init),
            storeURL: hasStore ? store : nil
        )
    }

    @Test("최소 버전보다 낮으면 필수 업데이트다")
    func requiresBelowMinimum() async {
        policies.set(.success(policy(minimum: "1.0.1", recommended: "1.2.0")))
        let gate = gate()

        await gate.check()

        #expect(gate.prompt == .required(storeURL: store))
    }

    @Test("최소 버전 이상이고 권장 버전보다 낮으면 권장 안내다")
    func recommendsBelowRecommended() async throws {
        policies.set(.success(policy(minimum: "1.0", recommended: "1.11.0")))
        let gate = gate(version: "1.2.0")

        await gate.check()

        #expect(gate.prompt == .recommended(version: try #require(AppVersion("1.11.0")), storeURL: try #require(store)))
    }

    @Test("두 값이 없거나 버전을 충족하면 안내가 없다")
    func noPromptWhenSatisfied() async {
        let gate = gate(version: "1.1.0")
        policies.set(.success(policy()))
        await gate.check()
        #expect(gate.prompt == nil)

        policies.set(.success(policy(minimum: "1.0.0", recommended: "1.1.0")))
        await gate.check()
        #expect(gate.prompt == nil)
    }

    @Test(
        "정책 조회가 실패하면 막지 않고 지금 안내를 둔다",
        arguments: [DomainError.network, .serialization, .server(status: 404, code: nil, requestId: nil)]
    )
    func failureKeepsPrompt(error: DomainError) async {
        let gate = gate()
        policies.set(.failure(error))
        await gate.check()
        #expect(gate.prompt == nil)

        policies.set(.success(policy(minimum: "2.0.0")))
        await gate.check()
        policies.set(.failure(error))
        await gate.check()
        #expect(gate.prompt == .required(storeURL: store))
    }

    @Test("스토어에서 돌아와 다시 조회했을 때 최소 버전이 충족되면 필수 화면을 걷는다")
    func clearsRequiredWhenSatisfied() async {
        let gate = gate()
        policies.set(.success(policy(minimum: "2.0.0")))
        await gate.check()

        policies.set(.success(policy(minimum: "1.0.0")))
        await gate.check()

        #expect(gate.prompt == nil)
    }

    @Test("권장 안내를 닫으면 같은 권장 버전은 24시간 동안 다시 띄우지 않는다")
    func dismissalLastsOneDay() async throws {
        policies.set(.success(policy(recommended: "1.1.0")))
        let gate = gate()
        await gate.check()

        gate.closeRecommendation()
        #expect(gate.prompt == nil)
        #expect(
            dismissals.lastDismissal()
                == AppUpdateDismissal(version: try #require(AppVersion("1.1.0")), dismissedAt: clock.now())
        )

        clock.advance(by: .seconds(24 * 60 * 60 - 1))
        await gate.check()
        #expect(gate.prompt == nil)

        clock.advance(by: .seconds(1))
        await gate.check()
        #expect(gate.prompt == .recommended(version: try #require(AppVersion("1.1.0")), storeURL: try #require(store)))
    }

    @Test("권장 버전이 바뀌면 24시간 안이어도 다시 띄운다")
    func newRecommendedVersionShowsAgain() async throws {
        policies.set(.success(policy(recommended: "1.1.0")))
        let gate = gate()
        await gate.check()
        gate.closeRecommendation()

        policies.set(.success(policy(recommended: "1.2.0")))
        await gate.check()

        #expect(gate.prompt == .recommended(version: try #require(AppVersion("1.2.0")), storeURL: try #require(store)))
    }

    @Test("기기 시각을 닫은 시각보다 앞으로 돌리면 다시 띄운다")
    func clockRollbackShowsAgain() async {
        policies.set(.success(policy(recommended: "1.1.0")))
        let gate = gate()
        await gate.check()
        gate.closeRecommendation()

        clock.setWallTime(clock.now().addingTimeInterval(-60))
        await gate.check()

        #expect(gate.prompt != nil)
    }

    @Test("스토어 링크가 없으면 권장 안내를 띄우지 않고 필수 화면은 띄운다")
    func missingStoreURL() async {
        let gate = gate()
        policies.set(.success(policy(recommended: "1.1.0", hasStore: false)))
        await gate.check()
        #expect(gate.prompt == nil)

        policies.set(.success(policy(minimum: "1.1.0", hasStore: false)))
        await gate.check()
        #expect(gate.prompt == .required(storeURL: nil))
    }

    @Test("426을 받으면 정책 조회 실패와 관계없이 필수 화면을 띄운다")
    func updateRequiredSignalShowsRequired() async {
        policies.set(.failure(.network))
        let gate = gate()
        let observing = Task { await gate.observeUpdateRequired() }
        defer { observing.cancel() }

        signals.continuation.yield()

        #expect(await waitUntil { gate.prompt == .required(storeURL: nil) })
    }

    @Test("426 뒤 정책을 받으면 스토어 링크를 채운다")
    func updateRequiredSignalFetchesStoreURL() async {
        policies.set(.success(policy(minimum: "1.0.1")))
        let gate = gate()
        let observing = Task { await gate.observeUpdateRequired() }
        defer { observing.cancel() }

        signals.continuation.yield()

        #expect(await waitUntil { gate.prompt == .required(storeURL: store) })
    }

    @Test("정책을 읽는 동안 426을 받으면 그 전에 보낸 응답으로 필수 화면을 걷지 않고 다시 읽는다")
    func updateRequiredWhileReading() async {
        let held = HeldPolicies(first: .success(policy()), then: .success(policy(minimum: "1.0.1")))
        let gate = AppUpdateGate(
            currentVersion: "1.0.0",
            policies: held,
            dismissals: dismissals,
            clock: clock,
            updateRequired: signals.stream
        )
        let observing = Task { await gate.observeUpdateRequired() }
        defer { observing.cancel() }
        let checking = Task { await gate.check() }
        #expect(await waitUntil { held.callCount == 1 })

        signals.continuation.yield()
        #expect(await waitUntil { gate.prompt == .required(storeURL: nil) })
        held.releaseFirst()
        await checking.value

        #expect(gate.prompt == .required(storeURL: store))
        #expect(held.callCount == 2)
    }

    @Test("필수 화면 버튼은 링크가 없으면 정책을 다시 읽어 받은 링크를 연다")
    func requiredButtonRefetches() async throws {
        policies.set(.success(policy(minimum: "2.0.0", hasStore: false)))
        let gate = gate()
        await gate.check()

        policies.set(.success(policy(minimum: "2.0.0")))
        #expect(await gate.requiredUpdateAction() == .openStore(try #require(store)))
        #expect(policies.callCount == 2)

        // 링크를 받은 뒤에는 다시 읽지 않습니다.
        #expect(await gate.requiredUpdateAction() == .openStore(try #require(store)))
        #expect(policies.callCount == 2)
    }

    @Test(
        "필수 화면 버튼은 다시 읽어도 링크를 받지 못하면 스토어를 열 수 없다고 알린다",
        arguments: [
            DomainResult<AppVersionPolicy>.success(
                AppVersionPolicy(minimumVersion: AppVersion("2.0.0"), recommendedVersion: nil, storeURL: nil)
            ),
            .failure(.network),
        ]
    )
    func requiredButtonWithoutLink(reread: DomainResult<AppVersionPolicy>) async {
        policies.set(.success(policy(minimum: "2.0.0", hasStore: false)))
        let gate = gate()
        await gate.check()

        policies.set(reread)
        #expect(await gate.requiredUpdateAction() == .storeUnavailable)
        #expect(gate.prompt == .required(storeURL: nil))
        #expect(policies.callCount == 2)
    }

    @Test("다시 읽은 정책이 더는 막지 않으면 스토어를 열지 않고 알리지도 않는다")
    func requiredButtonAfterLifted() async {
        policies.set(.success(policy(minimum: "2.0.0", hasStore: false)))
        let gate = gate()
        await gate.check()

        policies.set(.success(policy(minimum: "1.0.0", hasStore: false)))
        #expect(await gate.requiredUpdateAction() == nil)
        #expect(gate.prompt == nil)
    }

    @Test("필수 화면 버튼을 연달아 눌러도 정책은 한 번만 다시 읽고 결과도 한 번만 낸다")
    func requiredButtonCollapsesTaps() async {
        policies.set(.success(policy(minimum: "2.0.0", hasStore: false)))
        let gate = gate()
        await gate.check()
        let latch = policies.hold()

        let first = Task { await gate.requiredUpdateAction() }
        #expect(await waitUntil { policies.callCount == 2 })
        #expect(gate.isChecking)
        #expect(await gate.requiredUpdateAction() == nil)
        latch.open()

        #expect(await first.value == .storeUnavailable)
        #expect(policies.callCount == 2)
        #expect(!gate.isChecking)
    }

    @Test("필수 화면 버튼은 진행 중인 조회를 기다려 그 조회가 받은 링크를 연다")
    func requiredButtonJoinsReading() async throws {
        policies.set(.success(policy(minimum: "2.0.0", hasStore: false)))
        let gate = gate()
        await gate.check()
        let latch = policies.hold()
        policies.set(.success(policy(minimum: "2.0.0")))

        let foreground = Task { await gate.check() }
        #expect(await waitUntil { policies.callCount == 2 })
        let tap = Task { await gate.requiredUpdateAction() }
        await Task.yield()
        latch.open()

        #expect(await tap.value == .openStore(try #require(store)))
        await foreground.value
        #expect(policies.callCount == 2)
    }

    @Test("필수 화면 버튼은 진행 중인 조회도 링크를 받지 못하면 한 번 더 읽는다")
    func requiredButtonRereadsAfterJoinedReading() async throws {
        policies.set(.success(policy(minimum: "2.0.0", hasStore: false)))
        let gate = gate()
        await gate.check()
        let latch = policies.hold()

        let foreground = Task { await gate.check() }
        #expect(await waitUntil { policies.callCount == 2 })
        let tap = Task { await gate.requiredUpdateAction() }
        await Task.yield()
        policies.stopHolding()
        policies.set(.success(policy(minimum: "2.0.0")))
        latch.open()

        #expect(await tap.value == .openStore(try #require(store)))
        await foreground.value
        #expect(policies.callCount == 3)
    }

    @Test("이 앱의 버전 형식을 해석하지 못하면 정책으로 막지 않는다")
    func unparsableCurrentVersion() async {
        policies.set(.success(policy(minimum: "9.0.0", recommended: "9.0.0")))
        let gate = gate(version: "dev")

        await gate.check()

        #expect(gate.prompt == nil)
    }
}

@Suite("권장 안내 닫은 기록")
struct AppUpdateDismissalRecordTests {
    @Test("기기 suite에 버전과 시각을 남기고 다시 읽는다")
    func roundTrips() throws {
        let name = "test.app-update.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let record = AppUpdateDismissalRecord(defaults: defaults)
        #expect(record.lastDismissal() == nil)

        let dismissal = AppUpdateDismissal(
            version: try #require(AppVersion("1.1.0")),
            dismissedAt: Date(timeIntervalSince1970: 1_800_000_000)
        )
        record.record(dismissal)

        #expect(record.lastDismissal() == dismissal)
        #expect(defaults.string(forKey: "app_update_dismissed_version") == "1.1.0")
        #expect(defaults.double(forKey: "app_update_dismissed_at") == 1_800_000_000)
    }
}

/// 부른 순간의 `set` 값을 돌려줍니다. `hold()` 뒤의 조회는 그 문이 열릴 때까지 응답을 붙잡습니다.
private final class FakePolicies: AppVersionPolicySource {
    private struct State {
        var result: DomainResult<AppVersionPolicy> = .failure(.network)
        var calls = 0
        var latch: Latch?
    }

    private let state = Mutex(State())

    var callCount: Int {
        state.withLock { $0.calls }
    }

    func set(_ result: DomainResult<AppVersionPolicy>) {
        state.withLock { $0.result = result }
    }

    func hold() -> Latch {
        let latch = Latch()
        state.withLock { $0.latch = latch }
        return latch
    }

    /// 이미 붙잡은 조회는 그대로 두고 그 뒤 조회부터 바로 답합니다.
    func stopHolding() {
        state.withLock { $0.latch = nil }
    }

    func policy() async throws(CancellationError) -> DomainResult<AppVersionPolicy> {
        let (result, latch) = state.withLock { state in
            state.calls += 1
            return (state.result, state.latch)
        }
        await latch?.wait()
        return result
    }
}

/// 첫 조회는 `releaseFirst()`까지 응답을 붙잡고, 그 뒤 조회는 바로 `then`을 줍니다.
private final class HeldPolicies: AppVersionPolicySource {
    private let first: DomainResult<AppVersionPolicy>
    private let then: DomainResult<AppVersionPolicy>
    private let release = AsyncStream<Void>.makeStream()
    private let calls = Mutex(0)

    init(first: DomainResult<AppVersionPolicy>, then: DomainResult<AppVersionPolicy>) {
        (self.first, self.then) = (first, then)
    }

    var callCount: Int {
        calls.withLock { $0 }
    }

    func releaseFirst() {
        release.continuation.yield()
    }

    func policy() async throws(CancellationError) -> DomainResult<AppVersionPolicy> {
        let call = calls.withLock { count in
            count += 1
            return count
        }
        guard call == 1 else { return then }
        for await _ in release.stream { break }
        return first
    }
}

private final class FakeDismissals: AppUpdateDismissals {
    private let last = Mutex<AppUpdateDismissal?>(nil)

    func lastDismissal() -> AppUpdateDismissal? {
        last.withLock { $0 }
    }

    func record(_ dismissal: AppUpdateDismissal) {
        last.withLock { $0 = dismissal }
    }
}

private struct FixedDeviceId: DeviceIdAccess {
    func deviceId() async -> String? {
        "device-1"
    }
}

private struct NoSessionId: SessionIdAccess {
    func currentSessionId() -> Int64? {
        nil
    }
}
