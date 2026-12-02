import Foundation
import ManyakAnalytics
import ManyakCommon
import ManyakNetwork
import ManyakReport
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
    var events: [AnalyticsEvent] { tracked.withLock { $0 } }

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
        var holdsSubmissions = false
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
    /// 제출본 삭제 요청입니다. 테스트가 결과를 줄 때까지 기다립니다.
    let deletions = PendingCalls<Void>()
    /// 켜면 제출본 목록 응답도 테스트가 줄 때까지 기다립니다.
    let heldSubmissions = PendingCalls<[StorySubmission]>()
    var holdsSubmissions: Bool {
        get { state.withLock { $0.holdsSubmissions } }
        set { state.withLock { $0.holdsSubmissions = newValue } }
    }

    func myStories() async throws(CancellationError) -> DomainResult<[StudioStory]> {
        state.withLock { state in
            state.storyCalls += 1
            return state.stories
        }
    }

    func submissions() async throws(CancellationError) -> DomainResult<[StorySubmission]> {
        let (result, holds) = state.withLock { state in
            state.submissionCalls += 1
            return (state.submissions, state.holdsSubmissions)
        }
        return holds ? try await heldSubmissions.call() : result
    }

    func deleteSubmission(id: String) async throws(CancellationError) -> DomainResult<Void> {
        try await deletions.call()
    }
}

final class FakeStoryDeletion: StoryDeletion {
    let calls = PendingCalls<Void>()

    func deleteStory(id: String) async throws(CancellationError) -> DomainResult<Void> {
        try await calls.call()
    }
}

final class FakeStoryReports: StoryReporting {
    func report(_ submission: StoryReportSubmission) async throws(CancellationError) -> DomainResult<Void> {
        .success(())
    }
}

struct NoCrashes: CrashReporting {
    func setCrashKeys(_ keys: CrashKeys) {}
    func recordNonFatal(_ error: DomainError) {}
}

@MainActor
func studioOptions(deletion: FakeStoryDeletion = FakeStoryDeletion()) -> StudioOptionServices {
    StudioOptionServices(
        deletion: deletion,
        reports: StoryReportSubmitter(
            reports: FakeStoryReports(),
            analytics: AnalyticsLog(),
            crashes: NoCrashes(),
            showToast: { _ in }
        )
    )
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

    var discardSucceeds = true
    private(set) var discarded: [String] = []

    func discard(draftId: String, onServer: Bool) async -> Bool {
        discarded.append(draftId)
        guard discardSucceeds else { return false }
        drafts.removeAll { $0.draftId == draftId && $0.onServer == onServer }
        return true
    }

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

// MARK: 카드 값

func draft(_ id: String, stage: CreationDraftSummary.Stage) -> CreationDraftSummary {
    let resume: CreationDraftSummary.ResumePoint =
        switch stage {
        case .keyword: .keyword
        case .generatingStorylines, .storyline: .storyline
        case .additionalInfo: .additionalInfo(storylineIndex: 0)
        case .general: .general
        }
    return CreationDraftSummary(draftId: id, stage: stage, resumePoint: resume, createdAt: nil, onServer: false)
}

func completed(_ requestId: String, storyId: String) -> CompletionRequestSummary {
    CompletionRequestSummary(
        requestId: requestId,
        status: .completed(storyId: storyId, title: "제목"),
        submittedAt: .now,
        createdAt: nil
    )
}

func story(_ id: String) -> StudioStory {
    StudioStory(
        id: id,
        title: "제목",
        oneLineIntro: "",
        genres: [],
        thumbnailURL: nil,
        likeCount: 0,
        turnCount: 0,
        createdAt: nil,
        visibility: .public
    )
}

func submission(_ id: String, _ status: StorySubmission.Status) -> StorySubmission {
    StorySubmission(
        id: id,
        status: status,
        title: "",
        thumbnailURL: nil,
        submittedAt: nil,
        issueCount: 0,
        hasImageError: false
    )
}
