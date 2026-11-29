import Foundation

/// 진행 중인 세션 종료 정리의 재개 지점입니다. 정리를 끝내면 지웁니다.
///
/// 파괴적인 정리를 시작하기 전에 기기에 남아야 하므로 쓰기 결과를 돌려주지 않는 UserDefaults 대신 파일에 둡니다.
/// 앱을 지우면 함께 지워져 Keychain에 남는 토큰과 달리 재설치 판정에 섞이지 않습니다.
struct TerminationJournal: Codable, Sendable, Equatable {
    /// 정리를 시작한 세션 세대입니다. 프로세스마다 0부터 세므로 재개한 실행에서는 진단에만 씁니다.
    let generation: UInt64
    /// 마지막으로 끝낸 단계입니다.
    var step: TerminationStep
    /// 정리 끝에 기기 ID 파일에 쓸 새 값입니다. 중간에 프로세스가 끝나도 같은 값으로 이어 갑니다.
    let deviceId: String
}

/// 종료 정리의 필수 단계입니다. 선언 순서대로 실행하고 끝낸 단계만 저널에 남깁니다.
///
/// 원시 값은 저널 파일에 쓰는 값이라 출시 뒤 바꾸지 않습니다.
enum TerminationStep: String, Codable, Sendable, CaseIterable, Comparable {
    /// 저널을 남겼습니다. 아직 아무것도 지우지 않았습니다.
    case recorded
    case tokensCleared
    case storesCleared
    case providersCleared
    case deviceIdReplaced

    static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.order < rhs.order
    }

    private var order: Int {
        Self.allCases.firstIndex(of: self) ?? 0
    }
}

enum TerminationJournalRead: Sendable, Equatable {
    case absent
    case found(TerminationJournal)
    /// 파일은 있지만 읽거나 해석하지 못했습니다. 정리가 진행 중이었으므로 처음부터 다시 합니다.
    case damaged
}

/// 저널 저장 계약입니다. 테스트는 대역을 넘깁니다.
protocol TerminationJournalStorage: Sendable {
    func read() -> TerminationJournalRead
    /// 파일 하나를 통째로 바꿉니다. 실패하면 이전 내용이 남습니다.
    func write(_ journal: TerminationJournal) -> Bool
    /// 파일을 지웁니다. 파일이 없어도 성공입니다.
    func delete() -> Bool
}

/// Application Support의 백업 제외 파일 하나에 저널을 둡니다.
struct TerminationJournalFile: TerminationJournalStorage {
    private let fileURL: URL

    init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// 앱이 쓰는 파일 위치입니다. 이름은 출시 뒤 바꾸지 않습니다.
    /// 바꾸면 업데이트 직전에 끝나지 않은 정리를 찾지 못해 이전 회원의 데이터가 남은 채로 시작합니다.
    static let defaultFileURL = URL.applicationSupportDirectory.appending(
        path: "session-termination-journal",
        directoryHint: .notDirectory
    )

    func read() -> TerminationJournalRead {
        let data: Data
        do {
            data = try Data(contentsOf: fileURL)
        } catch CocoaError.fileReadNoSuchFile {
            return .absent
        } catch {
            return .damaged
        }
        guard let journal = try? JSONDecoder().decode(TerminationJournal.self, from: data) else { return .damaged }
        return .found(journal)
    }

    func write(_ journal: TerminationJournal) -> Bool {
        do {
            let data = try JSONEncoder().encode(journal)
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            return false
        }
        // 원자적 쓰기는 파일을 새로 만들어 바꾸므로 쓸 때마다 백업 제외 표시를 다시 붙입니다.
        // 백업에서 복원한 저널이 다른 기기의 정리를 다시 시작하지 않게 합니다.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var url = fileURL
        try? url.setResourceValues(values)
        return true
    }

    func delete() -> Bool {
        do {
            try FileManager.default.removeItem(at: fileURL)
        } catch CocoaError.fileNoSuchFile {
            return true
        } catch {
            return false
        }
        return true
    }
}
