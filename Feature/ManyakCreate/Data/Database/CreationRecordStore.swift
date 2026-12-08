import Foundation
import GRDB
import ManyakCommon
import Synchronization

/// 제작 데이터베이스의 읽기와 쓰기입니다. 모든 요청은 소유 회원 ID를 받아 그 회원의 행에만 닿습니다.
///
/// 회원 ID가 비면 읽기는 빈 결과, 쓰기는 `missingOwner`로 끝납니다. 데이터베이스는 처음 쓰일 때 열고,
/// 열지 못하면 그 요청을 `unavailable`로 끝낸 뒤 다음 요청에서 다시 엽니다. 파일을 지우거나 새로 만들지 않습니다.
/// 늦은 결과가 로그아웃 뒤 다른 회원의 기록을 바꾸지 않게 하는 세대 확인은 이 저장소를 부르는 쪽이 합니다.
public final class CreationRecordStore: CreationDataRemoval {
    enum StoreError: Error, Equatable {
        case missingOwner
        case unavailable
        /// 다른 회원이 같은 초안 ID의 행을 가지고 있어 쓰지 않았습니다.
        case ownedByAnotherMember
    }

    private let open: @Sendable () throws -> CreationDatabase
    private let database = Mutex<CreationDatabase?>(nil)

    /// 앱이 한 번 만듭니다. 파일은 Application Support의 `manyak.db`입니다.
    public convenience init() {
        self.init(open: { try CreationDatabase.open() })
    }

    init(open: @escaping @Sendable () throws -> CreationDatabase) {
        self.open = open
    }

    // MARK: 간편 제작 편집 행

    /// 날짜 없는 행은 뒤로, 나머지는 처음 저장한 시각의 최근 순입니다. 해석하지 못한 행은 지우지 않고 뺍니다.
    func pendingCreations(ownerId: String) async throws -> [PendingStoryCreationRecord] {
        guard !ownerId.isEmpty else { return [] }
        return try await read { db in
            try Self.decodedRows(
                PendingStoryCreationRecord.self,
                db: db,
                sql: """
                    SELECT * FROM pending_story_creation WHERE ownerId = ?
                    ORDER BY createdAt IS NULL, createdAt DESC
                    """,
                arguments: [ownerId]
            )
        }
    }

    func pendingCreation(draftId: String, ownerId: String) async throws -> PendingStoryCreationRecord? {
        guard !ownerId.isEmpty else { return nil }
        return try await read { db in
            try Self.decodedRows(
                PendingStoryCreationRecord.self,
                db: db,
                sql: "SELECT * FROM pending_story_creation WHERE draftId = ? AND ownerId = ?",
                arguments: [draftId, ownerId]
            ).first
        }
    }

    /// 같은 초안 ID의 행을 덮어씁니다. 처음 저장한 시각은 남기고 다른 회원의 행은 건드리지 않습니다.
    func savePendingCreation(_ record: PendingStoryCreationRecord) async throws {
        try requireOwner(record.ownerId)
        try await write { db in try Self.upsert(record, db: db) }
    }

    /// 같은 초안 ID의 행을 새 ID로 옮기고 서버 연결을 끊어 기기 초안으로 남깁니다. 옮긴 행이 있으면 `true`입니다.
    func detachPendingCreation(draftId: String, ownerId: String, newDraftId: String) async throws -> Bool {
        try requireOwner(ownerId)
        return try await write { db in
            try db.execute(
                sql: """
                    UPDATE pending_story_creation SET draftId = ?, serverDraftVersion = NULL
                    WHERE draftId = ? AND ownerId = ?
                    """,
                arguments: [newDraftId, draftId, ownerId]
            )
            return db.changesCount > 0
        }
    }

    func deletePendingCreation(draftId: String, ownerId: String) async throws {
        try requireOwner(ownerId)
        try await write { db in
            try db.execute(
                sql: "DELETE FROM pending_story_creation WHERE draftId = ? AND ownerId = ?",
                arguments: [draftId, ownerId]
            )
        }
    }

    // MARK: 완성 요청 행

    /// 날짜 없는 행은 뒤로, 나머지는 처음 저장한 시각과 제출 시각의 최근 순입니다.
    func completionRequests(ownerId: String) async throws -> [StoryCompletionRequestRecord] {
        guard !ownerId.isEmpty else { return [] }
        return try await read { db in
            try Self.decodedRows(
                StoryCompletionRequestRecord.self,
                db: db,
                sql: """
                    SELECT * FROM story_completion_request WHERE ownerId = ?
                    ORDER BY createdAt IS NULL, createdAt DESC, submittedAt DESC
                    """,
                arguments: [ownerId]
            ).map { $0.normalized() }
        }
    }

    /// 완성 요청 행을 넣고 그 초안의 편집 행을 같은 트랜잭션에서 지웁니다. 저장이 실패하면 둘 다 그대로입니다.
    /// 편집 행이 있으면 처음 저장한 시각을 그 행에서 잇습니다.
    func submitCompletion(_ request: StoryCompletionRequestRecord, removingDraftId draftId: String) async throws {
        try requireOwner(request.ownerId)
        try await write { db in
            var request = request
            if let createdAt = try Int64.fetchOne(
                db,
                sql: "SELECT createdAt FROM pending_story_creation WHERE draftId = ? AND ownerId = ?",
                arguments: [draftId, request.ownerId]
            ) {
                request.createdAt = createdAt
            }
            try request.insert(db)
            try db.execute(
                sql: "DELETE FROM pending_story_creation WHERE draftId = ? AND ownerId = ?",
                arguments: [draftId, request.ownerId]
            )
        }
    }

    /// 완성된 스토리를 기록합니다. 그 회원의 행 가운데 아직 완성 스토리가 기록되지 않은 행만 바꾸며 바꾼 행이 있으면 `true`입니다.
    @discardableResult
    func markCompleted(requestId: String, ownerId: String, storyId: String, storyTitle: String) async throws -> Bool {
        try requireOwner(ownerId)
        return try await write { db in
            try db.execute(
                sql: """
                    UPDATE story_completion_request SET status = ?, storyId = ?, storyTitle = ?
                    WHERE requestId = ? AND ownerId = ? AND (status = ? OR storyId IS NULL OR storyId = '')
                    """,
                arguments: [
                    CompletionRequestStatus.completed.rawValue, storyId, storyTitle, requestId, ownerId,
                    CompletionRequestStatus.pending.rawValue,
                ]
            )
            return db.changesCount > 0
        }
    }

    func deleteCompletionRequest(requestId: String, ownerId: String) async throws {
        try requireOwner(ownerId)
        try await write { db in
            try db.execute(
                sql: "DELETE FROM story_completion_request WHERE requestId = ? AND ownerId = ?",
                arguments: [requestId, ownerId]
            )
        }
    }

    /// 확정 실패한 완성 요청을 지우고 원 초안의 편집 행으로 되돌립니다. 한 트랜잭션이라 둘 중 하나만 남지 않습니다.
    /// 그 회원의 요청 행이 없으면 아무것도 쓰지 않고 `false`입니다.
    @discardableResult
    func demoteCompletion(requestId: String, restoring pending: PendingStoryCreationRecord) async throws -> Bool {
        try requireOwner(pending.ownerId)
        return try await write { db in
            try db.execute(
                sql: "DELETE FROM story_completion_request WHERE requestId = ? AND ownerId = ?",
                arguments: [requestId, pending.ownerId]
            )
            guard db.changesCount > 0 else { return false }
            try Self.upsert(pending, db: db)
            return true
        }
    }

    // MARK: 일반 제작 접수 연결

    func acceptedGeneralDrafts(ownerId: String) async throws -> [GeneralStoryDraftRecord] {
        guard !ownerId.isEmpty else { return [] }
        return try await read { db in
            try GeneralStoryDraftRecord.filter(Column("ownerId") == ownerId).fetchAll(db)
        }
    }

    func recordAcceptedGeneralDraft(_ record: GeneralStoryDraftRecord) async throws {
        try requireOwner(record.ownerId)
        try await write { db in try record.upsert(db) }
    }

    // MARK: 탈퇴

    public func removeCreationData(ownerId: String) async -> Bool {
        guard !ownerId.isEmpty else { return false }
        do {
            try await write { db in
                for table in [
                    PendingStoryCreationRecord.databaseTableName,
                    StoryCompletionRequestRecord.databaseTableName,
                    GeneralStoryDraftRecord.databaseTableName,
                ] {
                    try db.execute(sql: "DELETE FROM \(table) WHERE ownerId = ?", arguments: [ownerId])
                }
            }
            return true
        } catch {
            return false
        }
    }

    // MARK: 내부

    private func requireOwner(_ ownerId: String) throws {
        if ownerId.isEmpty { throw StoreError.missingOwner }
    }

    private func opened() throws -> CreationDatabase {
        try database.withLock { current in
            if let current { return current }
            do {
                let opened = try open()
                current = opened
                return opened
            } catch {
                throw StoreError.unavailable
            }
        }
    }

    private func read<T: Sendable>(_ body: @escaping @Sendable (Database) throws -> T) async throws -> T {
        try await opened().writer.read(body)
    }

    private func write<T: Sendable>(_ body: @escaping @Sendable (Database) throws -> T) async throws -> T {
        try await opened().writer.write(body)
    }

    /// 다른 회원이 같은 초안 ID를 가진 행이 있으면 덮지 않고 실패해 트랜잭션을 되돌립니다.
    private static func upsert(_ record: PendingStoryCreationRecord, db: Database) throws {
        try db.execute(
            sql: """
                INSERT INTO pending_story_creation
                    (draftId, ownerId, stage, generationCommand, completionCommand, generation, progress,
                     keywordSnapshot, createdAt, serverDraftVersion)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(draftId) DO UPDATE SET
                    stage = excluded.stage,
                    generationCommand = excluded.generationCommand,
                    completionCommand = excluded.completionCommand,
                    generation = excluded.generation,
                    progress = excluded.progress,
                    keywordSnapshot = excluded.keywordSnapshot,
                    createdAt = COALESCE(pending_story_creation.createdAt, excluded.createdAt),
                    serverDraftVersion = excluded.serverDraftVersion
                WHERE pending_story_creation.ownerId = excluded.ownerId
                """,
            arguments: [
                record.draftId, record.ownerId, record.stage.rawValue, record.generationCommand,
                record.completionCommand, record.generation, record.progress, record.keywordSnapshot,
                record.createdAt, record.serverDraftVersion,
            ]
        )
        if db.changesCount == 0 { throw StoreError.ownedByAnotherMember }
    }

    private static func decodedRows<Record: FetchableRecord>(
        _ type: Record.Type,
        db: Database,
        sql: String,
        arguments: StatementArguments
    ) throws -> [Record] {
        try Row.fetchAll(db, sql: sql, arguments: arguments).compactMap { try? Record(row: $0) }
    }
}
