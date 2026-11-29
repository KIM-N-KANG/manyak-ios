import Foundation
import ManyakAnalytics
import ManyakCommon
import ManyakNetwork
import ManyakTesting
import Synchronization

@testable import ManyakStudio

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

// MARK: 제작 탭 Store

final class AnalyticsLog: AnalyticsTracking {
    private let tracked = Mutex<[AnalyticsEvent]>([])

    var names: [String] { tracked.withLock { $0.map(\.name) } }

    func track(_ event: AnalyticsEvent) {
        tracked.withLock { $0.append(event) }
    }
}

@MainActor
final class CollectedEffects<Effect: Sendable> {
    private(set) var received: [Effect] = []

    init(_ effects: AsyncStream<Effect>) {
        Task { [weak self] in
            for await effect in effects {
                self?.received.append(effect)
            }
        }
    }
}

/// 서버 목록 대역입니다. 응답을 바로 돌려주고 호출 수를 셉니다.
final class FakeStudioLists: StudioLists {
    private struct State {
        var stories: DomainResult<[StudioStory]> = .success([])
        var submissions: DomainResult<[StorySubmission]> = .success([])
        var storyCalls = 0
        var submissionCalls = 0
    }

    private let state = Mutex(State())

    var stories: DomainResult<[StudioStory]> {
        get { state.withLock { $0.stories } }
        set { state.withLock { $0.stories = newValue } }
    }
    var submissions: DomainResult<[StorySubmission]> {
        get { state.withLock { $0.submissions } }
        set { state.withLock { $0.submissions = newValue } }
    }
    var storyCalls: Int { state.withLock { $0.storyCalls } }
    var submissionCalls: Int { state.withLock { $0.submissionCalls } }

    func myStories() async throws(CancellationError) -> DomainResult<[StudioStory]> {
        state.withLock { state in
            state.storyCalls += 1
            return state.stories
        }
    }

    func submissions() async throws(CancellationError) -> DomainResult<[StorySubmission]> {
        state.withLock { state in
            state.submissionCalls += 1
            return state.submissions
        }
    }
}

@MainActor
final class FakeProgress: CreationProgressAccess {
    var drafts: [CreationDraftSummary] = []
    var completions: [CompletionRequestSummary] = []
    private(set) var refreshDraftCalls = 0
    private(set) var refreshCompletionCalls = 0
    private(set) var deletedRequests: [String] = []
    private var continuations: [AsyncStream<CreationProgressChange>.Continuation] = []

    func drafts() async -> [CreationDraftSummary] { drafts }

    func refreshDrafts() async -> Bool {
        refreshDraftCalls += 1
        return true
    }

    func completionRequests() async -> [CompletionRequestSummary] { completions }

    func refreshCompletionRequests() async {
        refreshCompletionCalls += 1
    }

    func discard(draftId: String, onServer: Bool) async -> Bool { true }

    var deleteFails = false

    func deleteCompletionRequest(requestId: String) async -> Bool {
        deletedRequests.append(requestId)
        guard !deleteFails else { return false }
        completions.removeAll { $0.requestId == requestId }
        return true
    }

    func changes() -> AsyncStream<CreationProgressChange> {
        let (stream, continuation) = AsyncStream.makeStream(of: CreationProgressChange.self)
        continuations.append(continuation)
        return stream
    }

    func send(_ change: CreationProgressChange) {
        for continuation in continuations { continuation.yield(change) }
    }
}
