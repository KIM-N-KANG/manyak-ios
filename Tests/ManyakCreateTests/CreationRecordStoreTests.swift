import Foundation
import GRDB
import Synchronization
import Testing

@testable import ManyakCreate

@Suite("제작 데이터베이스")
struct CreationRecordStoreTests {
    private let database: CreationDatabase
    private let store: CreationRecordStore

    init() throws {
        let database = try CreationDatabase.inMemory()
        self.database = database
        store = CreationRecordStore(open: { database })
    }

    @Test("첫 마이그레이션은 명세의 테이블 세 개와 열을 만든다")
    func migrationCreatesTables() throws {
        let columns = try database.writer.read { db in
            try [
                "pending_story_creation", "story_completion_request", "general_story_draft",
            ].map { table in try db.columns(in: table).map(\.name) }
        }
        #expect(
            columns[0] == [
                "draftId", "ownerId", "stage", "generationCommand", "completionCommand", "generation", "progress",
                "keywordSnapshot", "createdAt", "serverDraftVersion",
            ]
        )
        #expect(
            columns[1] == [
                "requestId", "ownerId", "completionCommand", "generationCommand", "generation", "progress",
                "submittedAt", "status", "storyId", "storyTitle", "createdAt", "serverDraftVersion",
            ]
        )
        #expect(columns[2] == ["ownerId", "draftId", "acceptedSubmissionId"])
        let applied = try database.writer.read { db in try CreationDatabase.migrator.appliedMigrations(db) }
        #expect(applied == ["v1"])
    }

    @Test("회원 ID가 비면 읽기는 빈 결과이고 쓰기는 실패한다")
    func emptyOwner() async throws {
        #expect(try await store.pendingCreations(ownerId: "").isEmpty)
        await #expect(throws: CreationRecordStore.StoreError.missingOwner) {
            try await store.savePendingCreation(pending("d1", owner: ""))
        }
        await #expect(throws: CreationRecordStore.StoreError.missingOwner) {
            try await store.submitCompletion(request("r1", owner: ""), removingDraftId: "d1")
        }
        #expect(await store.removeCreationData(ownerId: "") == false)
    }

    @Test("빈 회원 ID는 데이터베이스 제약으로도 막는다")
    func emptyOwnerConstraint() throws {
        #expect(throws: DatabaseError.self) {
            try database.writer.write { db in try pending("d1", owner: "").insert(db) }
        }
    }

    @Test("다른 회원의 행은 읽지도, 덮지도, 지우지도 않는다")
    func ownerIsolation() async throws {
        try await store.savePendingCreation(pending("d1", owner: "a", progress: "A"))
        try await store.submitCompletion(request("r1", owner: "a"), removingDraftId: "none")

        #expect(try await store.pendingCreations(ownerId: "b").isEmpty)
        #expect(try await store.pendingCreation(draftId: "d1", ownerId: "b") == nil)
        #expect(try await store.completionRequests(ownerId: "b").isEmpty)

        await #expect(throws: CreationRecordStore.StoreError.ownedByAnotherMember) {
            try await store.savePendingCreation(pending("d1", owner: "b", progress: "B"))
        }
        try await store.deletePendingCreation(draftId: "d1", ownerId: "b")
        try await store.deleteCompletionRequest(requestId: "r1", ownerId: "b")
        #expect(try await store.markCompleted(requestId: "r1", ownerId: "b", storyId: "s", storyTitle: "t") == false)

        #expect(try await store.pendingCreation(draftId: "d1", ownerId: "a")?.progress == "A")
        #expect(try await store.completionRequests(ownerId: "a").map(\.status) == [.pending])
    }

    @Test("같은 초안을 다시 쓰면 내용은 바뀌고 처음 저장한 시각은 남는다")
    func rewriteKeepsCreatedAt() async throws {
        try await store.savePendingCreation(pending("d1", owner: "a", createdAt: 100, progress: "first"))
        var rewritten = pending("d1", owner: "a", createdAt: 999, progress: "second")
        rewritten.stage = .storyDraft
        rewritten.serverDraftVersion = 3
        try await store.savePendingCreation(rewritten)

        let saved = try #require(try await store.pendingCreation(draftId: "d1", ownerId: "a"))
        #expect(saved.createdAt == 100)
        #expect(saved.progress == "second")
        #expect(saved.stage == .storyDraft)
        #expect(saved.serverDraftVersion == 3)
    }

    @Test("날짜 없는 행은 뒤로, 나머지는 최근 순으로 읽는다")
    func ordering() async throws {
        try await store.savePendingCreation(pending("old", owner: "a", createdAt: 1))
        try await store.savePendingCreation(pending("none", owner: "a", createdAt: nil))
        try await store.savePendingCreation(pending("new", owner: "a", createdAt: 2))
        #expect(try await store.pendingCreations(ownerId: "a").map(\.draftId) == ["new", "old", "none"])

        try await store.submitCompletion(
            request("r-old", owner: "a", createdAt: 5, submittedAt: 1),
            removingDraftId: "x"
        )
        try await store.submitCompletion(
            request("r-new", owner: "a", createdAt: 5, submittedAt: 2),
            removingDraftId: "x"
        )
        try await store.submitCompletion(request("r-none", owner: "a", createdAt: nil), removingDraftId: "x")
        #expect(
            try await store.completionRequests(ownerId: "a").map(\.requestId) == ["r-new", "r-old", "r-none"]
        )
    }

    @Test("해석하지 못한 행은 지우지 않고 읽기에서 뺀다")
    func unreadableRowsAreSkipped() async throws {
        try await store.savePendingCreation(pending("good", owner: "a"))
        try await database.writer.write { db in
            try db.execute(
                sql: "INSERT INTO pending_story_creation (draftId, ownerId, stage) VALUES ('bad', 'a', 'UNKNOWN')"
            )
        }
        #expect(try await store.pendingCreations(ownerId: "a").map(\.draftId) == ["good"])
        let count = try await database.writer.read { db in
            try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM pending_story_creation") ?? 0
        }
        #expect(count == 2)
    }

    @Test("완성 제출은 요청 행을 넣고 편집 행을 지우며, 넣지 못하면 편집 행을 남긴다")
    func submitCompletionIsAtomic() async throws {
        try await store.savePendingCreation(pending("d1", owner: "a"))
        try await store.submitCompletion(request("r1", owner: "a"), removingDraftId: "d1")
        #expect(try await store.pendingCreations(ownerId: "a").isEmpty)
        #expect(try await store.completionRequests(ownerId: "a").map(\.requestId) == ["r1"])

        try await store.savePendingCreation(pending("d2", owner: "a"))
        await #expect(throws: DatabaseError.self) {
            // 같은 requestId를 다시 넣으면 실패하고 트랜잭션 전체가 취소됩니다.
            try await store.submitCompletion(request("r1", owner: "a"), removingDraftId: "d2")
        }
        #expect(try await store.pendingCreations(ownerId: "a").map(\.draftId) == ["d2"])
    }

    @Test("완료 기록은 스토리 ID가 있을 때만 완료로 읽는다")
    func completedNeedsStoryId() async throws {
        try await store.submitCompletion(request("r1", owner: "a"), removingDraftId: "x")
        #expect(try await store.markCompleted(requestId: "r1", ownerId: "a", storyId: "s1", storyTitle: "제목"))
        // 이미 완성 스토리를 기록한 행은 늦게 온 결과로 다시 덮지 않습니다.
        #expect(try await store.markCompleted(requestId: "r1", ownerId: "a", storyId: "s9", storyTitle: "늦음") == false)
        let completed = try await store.completionRequests(ownerId: "a")
        #expect(completed.map(\.status) == [.completed])
        #expect(completed.first?.storyTitle == "제목")

        try await store.submitCompletion(request("r2", owner: "b"), removingDraftId: "x")
        try await database.writer.write { db in
            try db.execute(sql: "UPDATE story_completion_request SET status = 'COMPLETED' WHERE requestId = 'r2'")
        }
        #expect(try await store.completionRequests(ownerId: "b").map(\.status) == [.pending])
        // 스토리 ID 없이 완료로 남은 행은 결과를 다시 기록할 수 있습니다.
        #expect(try await store.markCompleted(requestId: "r2", ownerId: "b", storyId: "s2", storyTitle: "제목"))
        #expect(try await store.completionRequests(ownerId: "b").map(\.status) == [.completed])
    }

    @Test("확정 실패는 요청 행을 지우고 편집 행으로 되돌리며, 다른 회원의 요청은 되돌리지 않는다")
    func demoteCompletion() async throws {
        try await store.submitCompletion(request("r1", owner: "a"), removingDraftId: "d1")
        #expect(try await store.demoteCompletion(requestId: "r1", restoring: pending("d1", owner: "b")) == false)
        #expect(try await store.pendingCreations(ownerId: "b").isEmpty)

        // 되돌릴 초안 ID를 다른 회원이 쓰고 있으면 요청 행도 지우지 않습니다.
        try await store.savePendingCreation(pending("taken", owner: "b"))
        await #expect(throws: CreationRecordStore.StoreError.ownedByAnotherMember) {
            try await store.demoteCompletion(requestId: "r1", restoring: pending("taken", owner: "a"))
        }
        #expect(try await store.completionRequests(ownerId: "a").map(\.requestId) == ["r1"])

        #expect(try await store.demoteCompletion(requestId: "r1", restoring: pending("d1", owner: "a")))
        #expect(try await store.completionRequests(ownerId: "a").isEmpty)
        #expect(try await store.pendingCreations(ownerId: "a").map(\.draftId) == ["d1"])
    }

    @Test("일반 제작 접수 연결은 회원별로 남는다")
    func acceptedGeneralDrafts() async throws {
        try await store.recordAcceptedGeneralDraft(.init(ownerId: "a", draftId: "g1", acceptedSubmissionId: "s1"))
        try await store.recordAcceptedGeneralDraft(.init(ownerId: "b", draftId: "g1", acceptedSubmissionId: "s2"))
        #expect(try await store.acceptedGeneralDrafts(ownerId: "a").map(\.acceptedSubmissionId) == ["s1"])
        #expect(try await store.acceptedGeneralDrafts(ownerId: "b").map(\.acceptedSubmissionId) == ["s2"])
    }

    @Test("탈퇴 삭제는 그 회원의 세 테이블 행만 지운다")
    func removeCreationData() async throws {
        for owner in ["a", "b"] {
            try await store.savePendingCreation(pending("d-\(owner)", owner: owner))
            try await store.submitCompletion(request("r-\(owner)", owner: owner), removingDraftId: "x")
            try await store.recordAcceptedGeneralDraft(
                .init(ownerId: owner, draftId: "g", acceptedSubmissionId: "s-\(owner)")
            )
        }
        #expect(await store.removeCreationData(ownerId: "a"))
        #expect(try await store.pendingCreations(ownerId: "a").isEmpty)
        #expect(try await store.completionRequests(ownerId: "a").isEmpty)
        #expect(try await store.acceptedGeneralDrafts(ownerId: "a").isEmpty)
        #expect(try await store.pendingCreations(ownerId: "b").count == 1)
        #expect(try await store.completionRequests(ownerId: "b").count == 1)
        #expect(try await store.acceptedGeneralDrafts(ownerId: "b").count == 1)
    }

    @Test("데이터베이스를 열지 못하면 그 요청만 실패하고 다음 요청에서 다시 연다")
    func reopensAfterFailure() async throws {
        let attempts = Mutex(0)
        let database = database
        let store = CreationRecordStore(open: {
            let attempt = attempts.withLock { count in
                count += 1
                return count
            }
            if attempt == 1 { throw CocoaError(.fileWriteNoPermission) }
            return database
        })
        await #expect(throws: CreationRecordStore.StoreError.unavailable) {
            try await store.savePendingCreation(pending("d1", owner: "a"))
        }
        try await store.savePendingCreation(pending("d1", owner: "a"))
        #expect(try await store.pendingCreations(ownerId: "a").count == 1)
        #expect(attempts.withLock { $0 } == 2)
    }

    @Test("파일 데이터베이스는 폴더를 만들고 기기 백업에서 빠진다")
    func fileDatabaseExcludedFromBackup() throws {
        let folder = URL.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: folder) }
        let fileURL = folder.appending(path: "nested/manyak.db", directoryHint: .notDirectory)

        let opened = try CreationDatabase.open(at: fileURL)
        try opened.writer.write { db in try pending("d1", owner: "a").insert(db) }
        let values = try fileURL.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)

        // 다시 열어도 마이그레이션을 반복하지 않고 행이 남습니다.
        let reopened = try CreationDatabase.open(at: fileURL)
        let count = try reopened.writer.read { db in try PendingStoryCreationRecord.fetchCount(db) }
        #expect(count == 1)
    }

    private func pending(
        _ draftId: String,
        owner: String,
        createdAt: Int64? = 1,
        progress: String? = nil
    ) -> PendingStoryCreationRecord {
        PendingStoryCreationRecord(
            draftId: draftId,
            ownerId: owner,
            stage: .keywordDraft,
            generationCommand: nil,
            completionCommand: nil,
            generation: nil,
            progress: progress,
            keywordSnapshot: "{}",
            createdAt: createdAt,
            serverDraftVersion: nil
        )
    }

    private func request(
        _ requestId: String,
        owner: String,
        createdAt: Int64? = 1,
        submittedAt: Int64 = 1
    ) -> StoryCompletionRequestRecord {
        StoryCompletionRequestRecord(
            requestId: requestId,
            ownerId: owner,
            completionCommand: "{}",
            generationCommand: nil,
            generation: "{}",
            progress: "{}",
            submittedAt: submittedAt,
            status: .pending,
            createdAt: createdAt,
            serverDraftVersion: nil
        )
    }
}
