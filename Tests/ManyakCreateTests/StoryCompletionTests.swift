import Foundation
import ManyakCommon
import ManyakTesting
import Synchronization
import Testing

@testable import ManyakCreate

extension CreationProgressRepository {
    /// 완성 요청을 다루지 않는 테스트의 저장소입니다. 완성 요청은 결과를 받지 않은 채 기다립니다.
    convenience init(
        records: CreationRecordStore,
        serverDrafts: any ServerDraftList,
        currentOwnerId: @escaping @MainActor () -> String?
    ) {
        self.init(
            records: records,
            serverDrafts: serverDrafts,
            completionRequests: FakeCompletionRequests(),
            trials: FakeTrials(),
            analytics: CreateAnalyticsLog(),
            clock: ManualClock(),
            currentOwnerId: currentOwnerId
        )
    }
}

/// 완성 POST와 복구 조회 대역입니다. 호출마다 테스트가 결과를 줄 때까지 기다립니다.
final class FakeCompletionRequests: StoryCompletionRequests {
    let completions = PendingCalls<CompletedStory>()
    let statuses = PendingCalls<CreationRequestStatus>()
    private let sent = Mutex<[StoryCompletionCommand]>([])

    var sentCommands: [StoryCompletionCommand] { sent.withLock { $0 } }

    func complete(_ command: StoryCompletionCommand) async throws(CancellationError) -> DomainResult<CompletedStory> {
        sent.withLock { $0.append(command) }
        return try await completions.call()
    }

    func creationStatus(
        requestId: String
    ) async throws(CancellationError) -> DomainResult<CreationRequestStatus> {
        try await statuses.call()
    }
}

@MainActor
@Suite("완성 요청 실행과 복구")
struct StoryCompletionTests {
    let store: CreationRecordStore
    let requests = FakeCompletionRequests()
    private let trials = FakeTrials()
    private let analytics = CreateAnalyticsLog()
    private let owner = OwnerBox("a")
    let clock = ManualClock()
    let repository: CreationProgressRepository

    init() throws {
        let database = try CreationDatabase.inMemory()
        store = CreationRecordStore(open: { database })
        repository = Self.repository(store, requests, trials, analytics, owner, clock)
    }

    /// 같은 기록과 서버 대역 위의 새 저장소입니다. 앱을 다시 실행한 것과 같습니다.
    func relaunched() -> CreationProgressRepository {
        Self.repository(store, requests, trials, analytics, owner, clock)
    }

    // 테스트 조립 인자를 그대로 넘기는 함수라 매개변수가 많습니다.
    // swiftlint:disable:next function_parameter_count
    private static func repository(
        _ store: CreationRecordStore,
        _ requests: FakeCompletionRequests,
        _ trials: FakeTrials,
        _ analytics: CreateAnalyticsLog,
        _ owner: OwnerBox,
        _ clock: ManualClock
    ) -> CreationProgressRepository {
        CreationProgressRepository(
            records: store,
            serverDrafts: FakeServerDrafts(),
            completionRequests: requests,
            trials: trials,
            analytics: analytics,
            clock: clock,
            currentOwnerId: { owner.value }
        )
    }

    nonisolated static let generation = StorylineGeneration(
        simpleCreationId: 42,
        storylines: [.init(id: 1, storyline: "첫 이야기"), .init(id: 2, storyline: "두 번째 이야기")]
    )
    private static let result = StorylineSessionResult(
        generation: generation,
        command: StorylineGenerationCommand(
            requestId: "g1",
            genreTagIds: [1],
            protagonist: .init(name: nil, gender: nil, featureTagIds: [101], customTags: []),
            supportingCharacters: []
        ),
        progress: CreationProgress(
            selectedStorylineIndex: 1,
            additionalInfoInputs: ["서울이 배경"],
            selectedRecommendations: ["반전 결말"],
            artStyle: "ANIME",
            visibility: "PRIVATE"
        )
    )
    static let command = StoryCompletionCommand(
        requestId: "c1",
        simpleCreationId: 42,
        storylineId: 2,
        additionalInfos: ["반전 결말", "서울이 배경"],
        artStyle: "ANIME",
        visibility: "PRIVATE",
        draftId: "d1"
    )

    /// 추가 정보 단계의 편집 행을 남긴 뒤 완성 요청을 냅니다.
    func submit(serverDraftVersion: Int64? = 3) async throws -> Bool {
        _ = await repository.saveResult(Self.result, draftId: "d1", serverDraftVersion: serverDraftVersion)
        let row = try #require(try await store.pendingCreation(draftId: "d1", ownerId: "a"))
        try await store.deletePendingCreation(draftId: "d1", ownerId: "a")
        try await store.savePendingCreation(row.withCreatedAt(7))
        return await repository.submitCompletion(
            Self.result,
            command: Self.command,
            serverDraftVersion: serverDraftVersion
        )
    }

    func requestRows() async throws -> [StoryCompletionRequestRecord] {
        try await store.completionRequests(ownerId: "a")
    }

    @Test("완성하면 요청 행을 남기며 편집 행을 지우고 처음 저장 시각을 잇는다. 201이면 완료로 기록하고 한 번만 알린다")
    func completesOnCreated() async throws {
        #expect(try await submit())
        let rows = try await requestRows()
        #expect(rows.map(\.requestId) == ["c1"])
        #expect(rows.first?.createdAt == 7)
        #expect(rows.first?.serverDraftVersion == 3)
        #expect(try await store.pendingCreation(draftId: "d1", ownerId: "a") == nil)
        #expect(await waitUntil { requests.completions.waitingCount == 1 })
        #expect(requests.sentCommands == [Self.command])

        requests.completions.resolve(.success(CompletedStory(id: "s1", title: "완성")))
        #expect(await waitUntil { trials.refreshCalls == 1 })
        #expect(
            await repository.completionRequests().map(\.status) == [.completed(storyId: "s1", title: "완성")]
        )
        #expect(analytics.names == ["client_storyCreate_completed"])
    }

    @Test("응답을 잃으면 진행 중으로 두고, 다음 실행에서 겹친 확인 계기는 한 번만 묻고 서버에 없으면 같은 요청을 다시 보낸다")
    func resendsWhenServerNeverReceived() async throws {
        #expect(try await submit())
        #expect(await waitUntil { requests.completions.waitingCount == 1 })
        requests.completions.resolve(.failure(.network))
        #expect(await repository.completionRequests().map(\.status) == [.completing])

        let repository = relaunched()
        let first = Task { await repository.refreshCompletionRequests() }
        let second = Task { await repository.refreshCompletionRequests() }
        #expect(await waitUntil { requests.statuses.waitingCount == 1 })
        requests.statuses.resolve(.failure(.server(status: 404, code: "NOT_FOUND", requestId: nil)))
        #expect(await waitUntil { requests.completions.waitingCount == 1 })
        #expect(requests.statuses.callCount == 1)
        #expect(requests.sentCommands == [Self.command, Self.command])

        requests.completions.resolve(.success(CompletedStory(id: "s1", title: "완성")))
        await first.value
        await second.value
        #expect(await repository.completionRequests().map(\.status) == [.completed(storyId: "s1", title: "완성")])
    }

    @Test(
        "서버가 받았을 수 있는 실패는 복구 조회 없이 진행 중으로 둔다",
        arguments: [DomainError.network, .unauthorized, .accountSuspended]
    )
    func keepsPendingWhenServerMayHaveReceived(_ error: DomainError) async throws {
        #expect(try await submit())
        #expect(await waitUntil { requests.completions.waitingCount == 1 })
        requests.completions.resolve(.failure(error))

        #expect(await waitUntil { repository.runningCompletionCount == 0 })
        #expect(requests.statuses.callCount == 0)
        #expect(try await requestRows().map(\.status) == [.pending])
        #expect(try await store.pendingCreation(draftId: "d1", ownerId: "a") == nil)
    }

    @Test("응답을 기다리는 사이 회원이 바뀌면 반영하지 않고 남겨, 그 회원이 돌아와 확인할 때 기록한다")
    func keepsResultForOwnerWhoLeft() async throws {
        #expect(try await submit())
        #expect(await waitUntil { requests.completions.waitingCount == 1 })
        owner.value = "b"
        requests.completions.resolve(.success(CompletedStory(id: "s1", title: "완성")))
        #expect(await waitUntil { repository.runningCompletionCount == 0 })
        #expect(try await requestRows().map(\.status) == [.pending])
        #expect(!analytics.names.contains("client_storyCreate_completed"))
        #expect(trials.refreshCalls == 0)

        owner.value = "a"
        let refresh = Task { await repository.refreshCompletionRequests() }
        #expect(await waitUntil { requests.statuses.waitingCount == 1 })
        requests.statuses.resolve(.success(.story(id: "s1", title: "완성")))
        await refresh.value
        #expect(try await requestRows().map(\.storyId) == ["s1"])
        #expect(analytics.names.filter { $0 == "client_storyCreate_completed" }.count == 1)
        #expect(trials.refreshCalls == 1)
    }

    @Test("내용 거절은 원 명령, 화풍, 공개 범위, 서버 연결과 처음 시각을 지킨 추가 정보 초안으로 되돌리고 알린다")
    func contentRejectionReturnsDraft() async throws {
        let changes = ChangeLog(repository.changes())
        #expect(try await submit())
        #expect(await waitUntil { requests.completions.waitingCount == 1 })
        requests.completions.resolve(
            .failure(.server(status: 422, code: "CONTENT_REJECTED", requestId: nil))
        )

        #expect(await waitUntil { changes.received.last == .completionFailed(.contentRejected) })
        #expect(requests.statuses.callCount == 0)
        #expect(try await requestRows().isEmpty)
        let row = try #require(try await store.pendingCreation(draftId: "d1", ownerId: "a"))
        #expect(row.stage == .storyDraft)
        #expect(row.createdAt == 7)
        #expect(row.serverDraftVersion == 3)
        let record = await repository.storylineRecord(draftId: "d1")
        #expect(
            record
                == .result(
                    Self.generation,
                    command: Self.result.command,
                    progress: Self.result.progress,
                    completion: Self.command,
                    serverDraftVersion: 3
                )
        )
    }

    @Test(
        "이프 부족을 포함한 그 밖의 실패는 복구 조회로 판정하고 서버에 없으면 사유 없는 일반 실패로 되돌린다",
        arguments: [(502, "BAD_GATEWAY"), (402, "INSUFFICIENT_CREDIT")]
    )
    func otherFailureChecksThenReturnsDraft(_ status: Int, _ code: String) async throws {
        let changes = ChangeLog(repository.changes())
        #expect(try await submit())
        #expect(await waitUntil { requests.completions.waitingCount == 1 })
        requests.completions.resolve(.failure(.server(status: status, code: code, requestId: nil)))
        #expect(await waitUntil { requests.statuses.waitingCount == 1 })
        requests.statuses.resolve(.failure(.server(status: 404, code: "NOT_FOUND", requestId: nil)))

        #expect(await waitUntil { changes.received.last == .completionFailed(.failed) })
        #expect(requests.sentCommands.count == 1)
        #expect(try await store.pendingCreation(draftId: "d1", ownerId: "a") != nil)
    }

    @Test(
        "다음 실행의 확인은 진행 중이면 두고, 완성이면 기록하고, 실패나 스토리라인 결과면 되돌리며 다시 보내지 않는다",
        arguments: [
            CreationRequestStatus.pending, .story(id: "s1", title: "제목"), .failed,
            .storylines(StoryCompletionTests.generation),
        ]
    )
    func checksStoredRequest(_ status: CreationRequestStatus) async throws {
        try await store.submitCompletion(storedRequest("r1", draftId: "d1"), removingDraftId: "d1")
        let refresh = Task { await repository.refreshCompletionRequests() }
        #expect(await waitUntil { requests.statuses.waitingCount == 1 })
        requests.statuses.resolve(.success(status))
        await refresh.value

        let rows = try await requestRows()
        let returned = try await store.pendingCreation(draftId: "d1", ownerId: "a")
        switch status {
        case .pending:
            #expect(rows.map(\.status) == [.pending])
        case .story:
            #expect(rows.map(\.storyId) == ["s1"])
        case .failed, .storylines:
            #expect(rows.isEmpty)
            #expect(returned?.stage == .storyDraft)
        }
        #expect(requests.sentCommands.isEmpty)
    }

    @Test("완성 요청은 앞에 선 임시 저장이 끝난 뒤에 남기고, 남긴 뒤 줄에 선 저장은 제출한 초안을 쓰지 않는다")
    func submissionIsSerializedWithSaves() async {
        let sessions = SimpleCreationSessions()
        sessions.open(draftId: "d1")
        sessions.updateStorylines(Self.result, draftId: "d1")
        let storage = GatedDraftStorage()
        let earlier = Task { await sessions.saveStorylines(draftId: "d1", storage: storage) }
        #expect(await waitUntil { storage.saves.waitingCount == 1 })

        let submit = Task {
            await sessions.submitCompletion(draftId: "d1") { _ in
                storage.events.append("submit")
                return true
            }
        }
        let later = Task { await sessions.saveStorylines(draftId: "d1", storage: storage, overwriting: 9) }
        storage.saves.resolve(.success(()))
        #expect(await earlier.value == .saved(serverDraftVersion: 1))
        #expect(await submit.value)
        #expect(await later.value == nil)
        #expect(storage.events == ["save", "submit"])
        #expect(sessions.storylines(draftId: "d1") == nil)
    }

    @Test("회원 ID가 없으면 확인하지 않는다")
    func skipsWithoutOwner() async throws {
        try await store.submitCompletion(storedRequest("r1", draftId: "d1"), removingDraftId: "x")
        owner.value = nil
        await repository.refreshCompletionRequests()
        #expect(requests.statuses.callCount == 0)
    }

    @Test("같은 입력이면 앞 요청의 ID를, 입력이나 화풍, 공개 범위가 다르면 새 ID를 쓴다")
    func reusesRequestIdForSameInput() {
        func command(_ previous: StoryCompletionCommand?, artStyle: String = "ANIME") -> StoryCompletionCommand {
            StoryCompletionCommand(
                reusing: previous,
                simpleCreationId: 42,
                storylineId: 2,
                additionalInfos: ["반전 결말", "서울이 배경"],
                artStyle: artStyle,
                visibility: "PRIVATE",
                draftId: "d1",
                newRequestId: { "new" }
            )
        }
        #expect(command(Self.command).requestId == "c1")
        #expect(command(Self.command, artStyle: "NONE").requestId == "new")
        #expect(command(nil).requestId == "new")
    }

    @Test("완성 명령은 없는 값도 null로 쓰고 공개 범위가 없던 명령은 비공개로 읽는다")
    func commandCoding() throws {
        let json = try #require(String(data: try JSONEncoder().encode(Self.command), encoding: .utf8))
        #expect(json.contains(#""visibility":"PRIVATE""#))
        let old = #"{"requestId":"c1","simpleCreationId":42,"storylineId":2,"artStyle":null}"#
        let decoded = try JSONDecoder().decode(StoryCompletionCommand.self, from: Data(old.utf8))
        #expect(decoded.visibility == "PRIVATE")
        #expect(decoded.additionalInfos.isEmpty)
        #expect(decoded.draftId == nil)
    }

    @Test("서버 초안 payload는 그 결과의 완성 요청을 싣고 읽으며, 다른 결과의 요청은 버린다")
    func payloadCarriesCompletion() throws {
        let payload = StoryDraftPayload(
            generation: Self.generation,
            command: Self.result.command,
            progress: Self.result.progress,
            completion: Self.command
        )
        let data = try JSONEncoder().encode(payload)
        let decoded = try JSONDecoder().decode(StoryDraftPayload.self, from: data)
        #expect(decoded.completion(for: Self.generation) == Self.command)
        #expect(decoded.completion(for: StorylineGeneration(simpleCreationId: 7, storylines: [])) == nil)

        let empty = StoryDraftPayload(generation: Self.generation, command: Self.result.command, progress: .init())
        let json = try #require(String(data: try JSONEncoder().encode(empty), encoding: .utf8))
        #expect(json.contains(#""completionRequest":null"#))
    }

    @Test("서버 초안을 이어 가며 처음 쓰는 기기 행과 완성 요청은 그 서버 초안의 처음 저장 시각을 잇는다")
    func carriesServerCreatedAt() async throws {
        let server = FakeServerDrafts()
        server.cards = [
            ServerDraftCard(
                draftId: "d1",
                mode: .simple(keyword: false),
                version: 2,
                title: nil,
                oneLineIntro: nil,
                thumbnailURL: nil,
                createdAt: Date(timeIntervalSince1970: 5)
            )
        ]
        let owner = owner
        let repository = CreationProgressRepository(
            records: store,
            serverDrafts: server,
            completionRequests: requests,
            trials: trials,
            analytics: analytics,
            clock: clock,
            currentOwnerId: { owner.value }
        )
        #expect(await repository.refreshDrafts())
        _ = await repository.saveResult(Self.result, draftId: "d1", serverDraftVersion: 2)
        #expect(try await store.pendingCreation(draftId: "d1", ownerId: "a")?.createdAt == 5000)
        _ = await repository.saveResult(Self.result, draftId: "d2", serverDraftVersion: 0)
        #expect(try await store.pendingCreation(draftId: "d2", ownerId: "a")?.createdAt != 5000)

        // 기기 행 없이 서버 초안에서 바로 완성해도 서버 초안의 시각을 잇습니다.
        try await store.deletePendingCreation(draftId: "d1", ownerId: "a")
        #expect(await repository.submitCompletion(Self.result, command: Self.command, serverDraftVersion: 2))
        #expect(try await requestRows().map(\.createdAt) == [5000])
    }

    private func storedRequest(_ requestId: String, draftId: String) -> StoryCompletionRequestRecord {
        let encoder = JSONEncoder()
        func json(_ value: some Encodable) -> String {
            String(data: (try? encoder.encode(value)) ?? Data(), encoding: .utf8) ?? ""
        }
        let command = StoryCompletionCommand(
            requestId: requestId,
            simpleCreationId: 42,
            storylineId: 2,
            additionalInfos: [],
            artStyle: "ANIME",
            visibility: "PUBLIC",
            draftId: draftId
        )
        return StoryCompletionRequestRecord(
            requestId: requestId,
            ownerId: "a",
            completionCommand: json(command),
            generationCommand: json(Self.result.command),
            generation: json(Self.generation),
            progress: json(CreationProgress()),
            submittedAt: Int64(clock.now().timeIntervalSince1970 * 1000),
            status: .pending,
            createdAt: 1,
            serverDraftVersion: nil
        )
    }
}

/// 서버 초안 저장이 테스트가 풀 때까지 기다리는 대역입니다.
@MainActor
private final class GatedDraftStorage: SimpleDraftStorage {
    let saves = PendingCalls<Void>()
    var events: [String] = []

    func openDraft(draftId: String, from resume: SimpleDraftResume) async -> SimpleDraftOpening { .failed }

    func saveKeywords(
        _ snapshot: KeywordDraftSnapshot,
        draftId: String,
        serverDraftVersion: Int64?
    ) async -> DraftSaveResult { .failed(.general) }

    func saveStorylines(
        _ result: StorylineSessionResult,
        draftId: String,
        serverDraftVersion: Int64?
    ) async -> DraftSaveResult {
        events.append("save")
        _ = try? await saves.call()
        return .saved(serverDraftVersion: 1)
    }
}

@MainActor
final class ChangeLog {
    private(set) var received: [CreationProgressChange] = []

    init(_ changes: AsyncStream<CreationProgressChange>) {
        Task { [weak self] in
            for await change in changes { self?.received.append(change) }
        }
    }
}

extension PendingStoryCreationRecord {
    fileprivate func withCreatedAt(_ createdAt: Int64) -> Self {
        var copy = self
        copy.createdAt = createdAt
        return copy
    }
}
