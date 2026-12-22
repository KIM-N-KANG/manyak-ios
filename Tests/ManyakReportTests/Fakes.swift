import Foundation
import ManyakAnalytics
import ManyakCommon
import ManyakNetwork
import ManyakTesting
import Synchronization

@testable import ManyakReport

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

func makeReportAPI(_ stub: HTTPStub) -> StoryReportAPI {
    StoryReportAPI(client: makeAuthorizedClient(stub))
}

func makeAuthorizedClient(_ stub: HTTPStub) -> AuthorizedHTTPClient {
    let configuration = HTTPConfiguration(
        baseURL: URL(string: "https://dev-api.manyak.app/api/v1/") ?? URL(filePath: "/"),
        appVersion: "1.0.0"
    )
    let client = HTTPClient(
        configuration: configuration,
        session: stub.session,
        deviceIds: FakeDeviceIds(),
        sessionIds: FakeSessionIds()
    )
    return AuthorizedHTTPClient(client: client, tokens: FakeAccessTokens())
}

final class AnalyticsLog: AnalyticsTracking, CrashReporting {
    private let tracked = Mutex<[AnalyticsEvent]>([])
    private let recorded = Mutex<[DomainError]>([])

    var events: [AnalyticsEvent] { tracked.withLock { $0 } }
    var nonFatals: [DomainError] { recorded.withLock { $0 } }

    func named(_ name: String) -> [AnalyticsEvent] {
        events.filter { $0.name == name }
    }

    func track(_ event: AnalyticsEvent) {
        tracked.withLock { $0.append(event) }
    }

    func setCrashKeys(_ keys: CrashKeys) {}

    func recordNonFatal(_ error: DomainError) {
        recorded.withLock { $0.append(error) }
    }
}

/// 열릴 때까지 응답을 붙잡습니다. 요청이 취소되면 기다림도 끝납니다.
final class Gate: Sendable {
    private let isOpen = Mutex(false)

    func open() {
        isOpen.withLock { $0 = true }
    }

    func wait() async throws {
        while !isOpen.withLock({ $0 }) {
            try await Task.sleep(for: .milliseconds(1))
        }
    }
}

final class AttemptCounter: Sendable {
    private let value = Mutex(0)

    var count: Int { value.withLock { $0 } }

    func next() -> Int {
        value.withLock {
            $0 += 1
            return $0
        }
    }
}

/// 취소를 무시하고 정한 결과를 돌려줍니다. 토큰 정리처럼 취소 뒤에 실패가 돌아오는 경로를 흉내 냅니다.
final class IgnoringCancellationReports: StoryReporting {
    private let gate: Gate
    private let result: DomainResult<Void>
    private let isStarted = Mutex(false)

    init(gate: Gate, result: DomainResult<Void>) {
        self.gate = gate
        self.result = result
    }

    var started: Bool { isStarted.withLock { $0 } }

    func report(_ submission: StoryReportSubmission) async throws(CancellationError) -> DomainResult<Void> {
        isStarted.withLock { $0 = true }
        await Task.detached { [gate] in try? await gate.wait() }.value
        return result
    }
}

@MainActor
final class ToastLog {
    private(set) var messages: [String] = []

    func show(_ message: String) {
        messages.append(message)
    }
}

/// 신고를 쓰는 화면 Store의 최소 형태입니다. 실제 소비 화면처럼 자기 State에 신고 상태를 둡니다.
@MainActor
final class ReportingStore: MviStore<ReportingStore.Intent, ReportingStore.Event, ReportingStore.State, Never> {
    enum Intent: Sendable {
        case report(StoryReportIntent)
    }

    enum Event: Sendable {
        case report(StoryReportEvent)
    }

    struct State {
        var report = StoryReportState()
    }

    private let controller: StoryReportController

    init(controller: StoryReportController) {
        self.controller = controller
        super.init(initialState: State())
    }

    override func handle(_ intent: Intent) async {
        switch intent {
        case .report(let reportIntent):
            controller.handle(reportIntent, state: state.report, store: self) { .report($0) }
        }
    }

    override nonisolated static func reduce(_ state: State, _ event: Event) -> State {
        var next = state
        switch event {
        case .report(let reportEvent):
            next.report = state.report.reduced(reportEvent)
        }
        return next
    }
}

/// 앱 조립처럼 제출기 하나를 만들고 화면 Store마다 컨트롤러를 붙입니다.
@MainActor
struct ReportHarness {
    let stub: HTTPStub
    let analytics: AnalyticsLog
    let toasts: ToastLog
    let submitter: StoryReportSubmitter

    init(handler: @escaping HTTPStub.Handler) {
        stub = HTTPStub(handler: handler)
        let analytics = AnalyticsLog()
        let toasts = ToastLog()
        self.analytics = analytics
        self.toasts = toasts
        submitter = StoryReportSubmitter(
            reports: makeReportAPI(stub),
            analytics: analytics,
            crashes: analytics,
            showToast: { toasts.show($0) }
        )
    }

    func makeStore(source: StoryReportSource = .storyDetail) -> ReportingStore {
        ReportingStore(controller: StoryReportController(source: source, submitter: submitter, analytics: analytics))
    }
}
