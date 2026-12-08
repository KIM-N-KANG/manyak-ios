import Foundation
import ManyakCommon
import Synchronization
import Testing

@testable import ManyakCreate

@MainActor
@Suite("제작 진행 카드")
struct CreationProgressRepositoryTests {
    private let store: CreationRecordStore
    private let server = FakeServerDrafts()
    private var owner = OwnerBox("a")

    init() throws {
        let database = try CreationDatabase.inMemory()
        store = CreationRecordStore(open: { database })
    }

    private func repository() -> CreationProgressRepository {
        let owner = owner
        return CreationProgressRepository(records: store, serverDrafts: server, currentOwnerId: { owner.value })
    }

    @Test("기기 기록은 단계에 맞는 이어서 만들 지점을 갖고, 고른 스토리라인이 있으면 추가 정보로 연다")
    func localCards() async throws {
        try await store.savePendingCreation(pending("k", stage: .keywordDraft, createdAt: 3))
        try await store.savePendingCreation(pending("g", stage: .storylineGeneration, createdAt: 2))
        try await store.savePendingCreation(
            pending("s", stage: .storyDraft, createdAt: 1, progress: #"{"selectedStorylineIndex":2,"x":1}"#)
        )
        try await store.savePendingCreation(pending("t", stage: .storyDraft, createdAt: nil, progress: "{}"))

        let drafts = await repository().drafts()
        #expect(drafts.map(\.draftId) == ["k", "g", "s", "t"])
        #expect(
            drafts.map(\.resumePoint) == [.keyword, .storyline, .additionalInfo(storylineIndex: 2), .storyline]
        )
        #expect(drafts.map(\.stage) == [.keyword, .generatingStorylines, .additionalInfo, .storyline])
        #expect(drafts.allSatisfy { !$0.onServer })
    }

    @Test("서버 카드는 기기 기록이나 완성 요청이 기록한 version 이하이면 가리고 더 크면 따로 보인다")
    func serverCardsAreHiddenByLinks() async throws {
        try await store.savePendingCreation(pending("same", stage: .keywordDraft, createdAt: 10, serverVersion: 3))
        try await store.savePendingCreation(pending("newer", stage: .keywordDraft, createdAt: 9, serverVersion: 3))
        try await store.submitCompletion(
            request("r1", draftId: "submitted", serverVersion: 5),
            removingDraftId: "submitted"
        )
        server.cards = [
            serverCard("same", version: 3, createdAt: 100),
            serverCard("newer", version: 4, createdAt: 50),
            serverCard("submitted", version: 5, createdAt: 40),
            serverCard("general", version: 1, createdAt: nil, general: true),
        ]
        let repository = repository()
        #expect(await repository.refreshDrafts())

        let drafts = await repository.drafts()
        #expect(drafts.map(\.id) == ["server/newer", "device/same", "device/newer", "server/general"])
        #expect(drafts.last?.stage == .general)
        #expect(drafts.last?.title == "일반")
    }

    @Test("등록을 접수한 일반 제작 초안은 서버가 아직 지우지 않았어도 카드에서 빼고 접수를 알린다")
    func acceptedGeneralDraftIsHidden() async throws {
        server.cards = [
            serverCard("g1", version: 1, createdAt: 2, general: true),
            serverCard("g2", version: 1, createdAt: 1, general: true),
        ]
        let repository = repository()
        #expect(await repository.refreshDrafts())
        var changes = repository.changes().makeAsyncIterator()
        #expect(await repository.recordGeneralAcceptance(draftId: "g1", submissionId: "s1", ownerId: "a"))
        #expect(await changes.next() == .submissionChanged)
        #expect(await repository.drafts().map(\.draftId) == ["g2"])
        #expect(await repository.isGeneralDraftAccepted("g1") == true)
        #expect(await repository.isGeneralDraftAccepted("g2") == false)
        owner.value = "b"
        #expect(await repository.isGeneralDraftAccepted("g1") == false)
    }

    @Test("서버 목록을 다시 읽지 못하면 같은 회원의 마지막 목록을 쓰고 다른 회원이면 버린다")
    func serverCacheIsPerOwner() async throws {
        server.cards = [serverCard("s1", version: 1, createdAt: 1)]
        let repository = repository()
        #expect(await repository.refreshDrafts())
        server.fails = true
        #expect(await repository.refreshDrafts() == false)
        #expect(await repository.drafts().map(\.draftId) == ["s1"])

        owner.value = "b"
        #expect(await repository.refreshDrafts() == false)
        #expect(await repository.drafts().isEmpty)
        owner.value = "a"
        #expect(await repository.drafts().isEmpty)
    }

    @Test("회원 ID가 없으면 빈 목록이다")
    func noOwner() async throws {
        try await store.savePendingCreation(pending("k", stage: .keywordDraft, createdAt: 1))
        owner.value = nil
        let repository = repository()
        #expect(await repository.drafts().isEmpty)
        #expect(await repository.completionRequests().isEmpty)
        #expect(await repository.refreshDrafts() == false)
    }

    @Test("완성 요청은 완료되면 스토리 ID와 제목을 싣는다")
    func completionSummaries() async throws {
        try await store.submitCompletion(request("r1", draftId: "d1"), removingDraftId: "d1")
        try await store.submitCompletion(request("r2", draftId: "d2"), removingDraftId: "d2")
        try await store.markCompleted(requestId: "r2", ownerId: "a", storyId: "s2", storyTitle: "완성")
        let summaries = await repository().completionRequests()
        #expect(Set(summaries.map(\.status)) == [.completing, .completed(storyId: "s2", title: "완성")])
    }

    @Test("기기 카드를 지우면 그 기록이 가린 서버 초안을 먼저 지우고, 서버 삭제가 실패하면 기록을 남긴다")
    func discardDeviceCard() async throws {
        try await store.savePendingCreation(pending("d1", stage: .keywordDraft, createdAt: 1, serverVersion: 2))
        server.cards = [serverCard("d1", version: 2, createdAt: 1)]
        let repository = repository()
        await repository.refreshDrafts()

        server.deleteFails = true
        #expect(await repository.discard(draftId: "d1", onServer: false) == false)
        #expect(try await store.pendingCreation(draftId: "d1", ownerId: "a") != nil)

        server.deleteFails = false
        let changes = repository.changes()
        #expect(await repository.discard(draftId: "d1", onServer: false))
        #expect(server.deleted == ["d1"])
        #expect(try await store.pendingCreation(draftId: "d1", ownerId: "a") == nil)
        #expect(await repository.drafts().isEmpty)
        var iterator = changes.makeAsyncIterator()
        #expect(await iterator.next() == .recordsChanged)
    }

    @Test("기기 기록보다 큰 version으로 따로 보이는 서버 카드는 기기 카드를 지워도 남긴다")
    func discardKeepsNewerServerCard() async throws {
        try await store.savePendingCreation(pending("d1", stage: .keywordDraft, createdAt: 1, serverVersion: 2))
        server.cards = [serverCard("d1", version: 3, createdAt: 1)]
        let repository = repository()
        await repository.refreshDrafts()
        #expect(await repository.discard(draftId: "d1", onServer: false))
        #expect(server.deleted.isEmpty)
        #expect(await repository.drafts().map(\.id) == ["server/d1"])
    }

    @Test("로그아웃 정리는 서버 초안 목록을 비우고 기기 기록은 남긴다")
    func clearUserData() async throws {
        try await store.savePendingCreation(pending("d1", stage: .keywordDraft, createdAt: 1))
        server.cards = [serverCard("s1", version: 1, createdAt: 2)]
        let repository = repository()
        await repository.refreshDrafts()
        #expect(await repository.clearUserData())
        #expect(await repository.drafts().map(\.id) == ["device/d1"])
    }

    @Test("서버 카드를 지우면 서버 초안만 지운다")
    func discardServerCard() async throws {
        try await store.savePendingCreation(pending("d1", stage: .keywordDraft, createdAt: 1))
        server.cards = [serverCard("d2", version: 1, createdAt: 2)]
        let repository = repository()
        await repository.refreshDrafts()
        #expect(await repository.discard(draftId: "d2", onServer: true))
        #expect(server.deleted == ["d2"])
        #expect(await repository.drafts().map(\.id) == ["device/d1"])
    }

    private func pending(
        _ draftId: String,
        stage: PendingCreationStage,
        createdAt: Int64?,
        serverVersion: Int64? = nil,
        progress: String? = nil
    ) -> PendingStoryCreationRecord {
        PendingStoryCreationRecord(
            draftId: draftId,
            ownerId: "a",
            stage: stage,
            generationCommand: nil,
            completionCommand: nil,
            generation: nil,
            progress: progress,
            keywordSnapshot: nil,
            createdAt: createdAt,
            serverDraftVersion: serverVersion
        )
    }

    private func request(
        _ requestId: String,
        draftId: String,
        serverVersion: Int64? = nil
    )
        -> StoryCompletionRequestRecord
    {
        StoryCompletionRequestRecord(
            requestId: requestId,
            ownerId: "a",
            completionCommand: #"{"requestId":"\#(requestId)","draftId":"\#(draftId)"}"#,
            generationCommand: nil,
            generation: "{}",
            progress: "{}",
            submittedAt: 1,
            status: .pending,
            createdAt: 1,
            serverDraftVersion: serverVersion
        )
    }

    private func serverCard(
        _ draftId: String,
        version: Int64,
        createdAt: TimeInterval?,
        general: Bool = false
    )
        -> ServerDraftCard
    {
        ServerDraftCard(
            draftId: draftId,
            mode: general ? .general : .simple(keyword: true),
            version: version,
            title: general ? "일반" : nil,
            oneLineIntro: nil,
            thumbnailURL: nil,
            createdAt: createdAt.map { Date(timeIntervalSince1970: $0 / 1000) }
        )
    }
}

@MainActor
final class OwnerBox {
    var value: String?
    init(_ value: String?) { self.value = value }
}

final class FakeServerDrafts: ServerDraftList, Sendable {
    private struct State {
        var cards: [ServerDraftCard] = []
        var fails = false
        var deleteFails = false
        var deleted: [String] = []
        var details: [String: ServerDraftDetail] = [:]
        var detailFails = false
        var saveResults: [DomainResult<Int64>] = []
        var saved: [(id: String, body: SimpleDraftSaveBody)] = []
        var saveDelay: Duration?
    }

    private let state = Mutex(State())

    /// 상세 응답입니다. 없는 ID는 404입니다.
    var details: [String: ServerDraftDetail] {
        get { state.withLock { $0.details } }
        set { state.withLock { $0.details = newValue } }
    }
    var detailFails: Bool {
        get { state.withLock { $0.detailFails } }
        set { state.withLock { $0.detailFails = newValue } }
    }
    /// 저장 응답을 앞에서부터 씁니다. 비면 version 1부터 올려 성공합니다.
    var saveResults: [DomainResult<Int64>] {
        get { state.withLock { $0.saveResults } }
        set { state.withLock { $0.saveResults = newValue } }
    }
    var saved: [(id: String, body: SimpleDraftSaveBody)] { state.withLock { $0.saved } }
    /// 저장 요청을 받은 뒤 응답까지 걸리는 시간입니다.
    var saveDelay: Duration? {
        get { state.withLock { $0.saveDelay } }
        set { state.withLock { $0.saveDelay = newValue } }
    }

    func draft(id: String) async throws(CancellationError) -> DomainResult<ServerDraftDetail> {
        state.withLock { state in
            if state.detailFails { return .failure(.network) }
            guard let detail = state.details[id] else {
                return .failure(.server(status: 404, code: nil, requestId: nil))
            }
            return .success(detail)
        }
    }

    func saveDraft(id: String, body: SimpleDraftSaveBody) async throws(CancellationError) -> DomainResult<Int64> {
        let (result, delay) = state.withLock { state in
            state.saved.append((id, body))
            let result: DomainResult<Int64> =
                state.saveResults.isEmpty ? .success(Int64(state.saved.count)) : state.saveResults.removeFirst()
            return (result, state.saveDelay)
        }
        if let delay { try? await Task.sleep(for: delay) }
        return result
    }

    var cards: [ServerDraftCard] {
        get { state.withLock { $0.cards } }
        set { state.withLock { $0.cards = newValue } }
    }
    var fails: Bool {
        get { state.withLock { $0.fails } }
        set { state.withLock { $0.fails = newValue } }
    }
    var deleteFails: Bool {
        get { state.withLock { $0.deleteFails } }
        set { state.withLock { $0.deleteFails = newValue } }
    }
    var deleted: [String] { state.withLock { $0.deleted } }

    func draftCards() async throws(CancellationError) -> DomainResult<[ServerDraftCard]> {
        state.withLock { $0.fails ? .failure(.network) : .success($0.cards) }
    }

    func deleteDraft(id: String) async throws(CancellationError) -> DomainResult<Void> {
        state.withLock { state in
            if state.deleteFails { return .failure(.network) }
            state.deleted.append(id)
            return .success(())
        }
    }
}
