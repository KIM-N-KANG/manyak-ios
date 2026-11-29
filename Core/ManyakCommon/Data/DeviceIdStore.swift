import Foundation

/// 기기 ID의 기준 저장소입니다. Application Support의 백업 제외 파일 하나에 둡니다.
///
/// UserDefaults에 두면 기기 백업으로 다른 기기에 같은 값이 복원됩니다.
/// 보호 데이터에 접근할 수 없는 첫 잠금 해제 전에는 부르지 않습니다. 그때 만든 값은 저장되지 않을 수 있습니다.
public actor DeviceIdStore: DeviceIdAccess {
    private let fileURL: URL
    private var cached: String?

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// 앱이 쓰는 파일 위치입니다. 출시 뒤에는 바꾸지 않습니다.
    public static func defaultFileURL() throws -> URL {
        let support = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return support.appending(path: "device-id", directoryHint: .notDirectory)
    }

    // 액터 안에서 기다림 없이 읽고 쓰므로 동시에 불러도 값을 두 번 만들지 않습니다.
    public func deviceId() -> String? {
        if let cached { return cached }
        switch read() {
        case .found(let value):
            // 쓰기와 표시 사이에 프로세스가 끝났을 수 있어 읽을 때도 백업 제외 표시를 붙입니다.
            excludeFromBackup()
            cached = value
            return value
        case .missing:
            let generated = UUID().uuidString.lowercased()
            guard write(generated) else { return nil }
            cached = generated
            return generated
        case .unreadable:
            // 있는 파일을 읽지 못했을 때 새로 만들면 기기 ID가 바뀌므로 만들지 않습니다.
            return nil
        }
    }

    /// 로그아웃 정리가 저널에 고정한 새 값으로 바꿉니다. 같은 값으로 다시 불러도 결과가 같습니다.
    /// 실패를 돌려주면 정리 흐름이 재시도합니다. 실패하면 이전 값을 계속 씁니다.
    public func replace(with newValue: String) -> Bool {
        precondition(!newValue.isEmpty, "기기 ID는 빈 값일 수 없습니다.")
        guard write(newValue) else { return false }
        cached = newValue
        return true
    }

    private enum ReadResult {
        case found(String)
        case missing
        case unreadable
    }

    private func read() -> ReadResult {
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch CocoaError.fileReadNoSuchFile {
            return .missing
        } catch {
            return .unreadable
        }
        // 내용이 비거나 깨졌으면 쓸 수 없는 값이므로 새로 만듭니다.
        let value = String(bytes: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? .missing : .found(value)
    }

    private func write(_ value: String) -> Bool {
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data(value.utf8).write(
                to: fileURL,
                options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
            )
        } catch {
            return false
        }
        // 원자적 쓰기는 파일을 새로 만들어 바꾸므로 백업 제외 표시를 쓸 때마다 다시 붙입니다.
        // 표시에 실패해도 파일은 이미 새 값이므로 쓰기는 성공으로 보고 다음 읽기에서 다시 붙입니다.
        excludeFromBackup()
        return true
    }

    private func excludeFromBackup() {
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var url = fileURL
        try? url.setResourceValues(values)
    }
}
