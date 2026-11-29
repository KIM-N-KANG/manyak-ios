import Foundation
import GRDB

/// 제작 데이터베이스 `manyak.db`입니다. 이 타깃만 열고 테이블은 세 개입니다.
///
/// 파일 이름, 위치, 테이블과 열 이름, 마이그레이션 이름은 출시 뒤 바꾸지 않습니다.
/// 스키마를 바꾸려면 등록한 마이그레이션을 고치지 않고 새 마이그레이션을 뒤에 더합니다.
/// 실패했다고 파일을 지우거나 다시 만드는 동작은 두지 않습니다.
final class CreationDatabase: Sendable {
    static let defaultFileURL = URL.applicationSupportDirectory.appending(
        path: "manyak.db",
        directoryHint: .notDirectory
    )

    let writer: any DatabaseWriter

    init(writer: any DatabaseWriter) throws {
        self.writer = writer
        try Self.migrator.migrate(writer)
    }

    /// 파일을 엽니다. 처음이면 폴더와 테이블을 만들고 파일을 기기 백업에서 뺍니다.
    static func open(at fileURL: URL = defaultFileURL) throws -> CreationDatabase {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        let pool = try DatabasePool(path: fileURL.path(percentEncoded: false))
        let database = try CreationDatabase(writer: pool)
        // WAL 보조 파일도 회원 제작 기록을 담으므로 함께 뺍니다. 아직 없는 파일은 건너뜁니다.
        for suffix in ["", "-wal", "-shm"] {
            var url = URL(filePath: fileURL.path(percentEncoded: false) + suffix)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? url.setResourceValues(values)
        }
        return database
    }

    /// 테스트가 쓰는 메모리 데이터베이스입니다.
    static func inMemory() throws -> CreationDatabase {
        try CreationDatabase(writer: DatabaseQueue())
    }

    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
            try db.create(table: PendingStoryCreationRecord.databaseTableName) { table in
                table.primaryKey("draftId", .text)
                table.column("ownerId", .text).notNull().check { length($0) > 0 }.indexed()
                table.column("stage", .text).notNull()
                table.column("generationCommand", .text)
                table.column("completionCommand", .text)
                table.column("generation", .text)
                table.column("progress", .text)
                table.column("keywordSnapshot", .text)
                table.column("createdAt", .integer)
                table.column("serverDraftVersion", .integer)
            }
            try db.create(table: StoryCompletionRequestRecord.databaseTableName) { table in
                table.primaryKey("requestId", .text)
                table.column("ownerId", .text).notNull().check { length($0) > 0 }.indexed()
                table.column("completionCommand", .text).notNull()
                table.column("generationCommand", .text)
                table.column("generation", .text).notNull()
                table.column("progress", .text).notNull()
                table.column("submittedAt", .integer).notNull()
                table.column("status", .text).notNull()
                table.column("storyId", .text)
                table.column("storyTitle", .text)
                table.column("createdAt", .integer)
                table.column("serverDraftVersion", .integer)
            }
            try db.create(table: GeneralStoryDraftRecord.databaseTableName) { table in
                table.column("ownerId", .text).notNull().check { length($0) > 0 }
                table.column("draftId", .text).notNull()
                table.column("acceptedSubmissionId", .text).notNull()
                table.primaryKey(["ownerId", "draftId"])
            }
        }
        return migrator
    }
}
