import Foundation
import Testing

@testable import ManyakAuth

@Suite("종료 저널 파일")
struct TerminationJournalFileTests {
    private let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    private var fileURL: URL {
        directory.appending(path: "session-termination-journal")
    }

    @Test("쓴 저널을 그대로 읽고 백업에서 뺀다. 지운 뒤와 두 번 지워도 없음이다")
    func roundTrips() throws {
        let file = TerminationJournalFile(fileURL: fileURL)
        let journal = TerminationJournal(generation: 3, step: .storesCleared, deviceId: "device-new")
        #expect(file.read() == .absent)

        #expect(file.write(journal))

        #expect(file.read() == .found(journal))
        #expect(try fileURL.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup == true)
        #expect(file.delete())
        #expect(file.delete())
        #expect(file.read() == .absent)
    }

    @Test("해석할 수 없는 파일은 손상이다")
    func readsDamagedFile() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("{".utf8).write(to: fileURL)

        #expect(TerminationJournalFile(fileURL: fileURL).read() == .damaged)
    }

    @Test("단계와 기기 ID 후보는 이름 키로 저장한다")
    func encodesStepNames() throws {
        let data = try JSONEncoder().encode(
            TerminationJournal(generation: 0, step: .providersCleared, deviceId: "device-new")
        )
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])

        #expect(object["step"] as? String == "providersCleared")
        #expect(object["deviceId"] as? String == "device-new")
    }
}
