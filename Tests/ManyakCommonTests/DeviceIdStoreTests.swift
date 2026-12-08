import Foundation
import Testing

@testable import ManyakCommon

@Suite("기기 ID 저장")
struct DeviceIdStoreTests {
    private let directory = FileManager.default.temporaryDirectory.appending(path: "DeviceIdStoreTests-\(UUID())")

    private var fileURL: URL {
        directory.appending(path: "device-id")
    }

    @Test("처음 읽을 때 소문자 UUID를 만들어 저장하고 다음 실행에도 같은 값을 읽는다")
    func createsOnceAndPersists() async throws {
        let first = await DeviceIdStore(fileURL: fileURL).deviceId()
        let value = try #require(first)
        #expect(UUID(uuidString: value) != nil)
        #expect(value == value.lowercased())

        let nextLaunch = await DeviceIdStore(fileURL: fileURL).deviceId()

        #expect(nextLaunch == value)
    }

    @Test("동시에 처음 읽어도 값을 하나만 만든다")
    func concurrentFirstReadsShareOneValue() async {
        let store = DeviceIdStore(fileURL: fileURL)

        let values = await withTaskGroup(of: String?.self) { group in
            for _ in 0..<20 {
                group.addTask { await store.deviceId() }
            }
            return await group.reduce(into: Set<String?>()) { $0.insert($1) }
        }

        #expect(values.count == 1)
        #expect(values.first != nil)
    }

    @Test("기기 ID 파일은 기기 백업에서 제외한다")
    func excludesFileFromBackup() async throws {
        _ = await DeviceIdStore(fileURL: fileURL).deviceId()

        let values = try fileURL.resourceValues(forKeys: [.isExcludedFromBackupKey])

        #expect(values.isExcludedFromBackup == true)
    }

    @Test("백업 제외 표시가 없는 기존 파일은 읽을 때 표시를 붙인다")
    func marksExistingFileOnRead() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("existing-id".utf8).write(to: fileURL)

        let value = await DeviceIdStore(fileURL: fileURL).deviceId()

        #expect(value == "existing-id")
        let values = try fileURL.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)
    }

    @Test("교체한 값을 바로 돌려주고 다음 실행에도 읽으며 백업 제외를 유지한다")
    func replacePersists() async throws {
        let store = DeviceIdStore(fileURL: fileURL)
        let old = await store.deviceId()

        #expect(await store.replace(with: "new-device-id"))

        #expect(old != "new-device-id")
        #expect(await store.deviceId() == "new-device-id")
        #expect(await DeviceIdStore(fileURL: fileURL).deviceId() == "new-device-id")
        let values = try fileURL.resourceValues(forKeys: [.isExcludedFromBackupKey])
        #expect(values.isExcludedFromBackup == true)
    }

    @Test("있는 파일을 읽지 못하면 새 값을 만들지 않고 nil을 돌려준다")
    func unreadableFileDoesNotRegenerate() async throws {
        // 같은 경로에 폴더가 있으면 파일로 읽지 못합니다.
        try FileManager.default.createDirectory(at: fileURL, withIntermediateDirectories: true)

        let value = await DeviceIdStore(fileURL: fileURL).deviceId()

        #expect(value == nil)
        var isDirectory: ObjCBool = false
        #expect(FileManager.default.fileExists(atPath: fileURL.path(), isDirectory: &isDirectory))
        #expect(isDirectory.boolValue)
    }

    @Test("저장하지 못하면 nil을 돌려주고 교체도 실패를 알린다")
    func unwritableLocationFails() async throws {
        // 상위 경로가 파일이면 폴더를 만들 수 없습니다.
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let blocker = directory.appending(path: "blocker")
        try Data("x".utf8).write(to: blocker)
        let store = DeviceIdStore(fileURL: blocker.appending(path: "device-id"))

        #expect(await store.deviceId() == nil)
        #expect(await store.replace(with: "new-device-id") == false)
    }
}
