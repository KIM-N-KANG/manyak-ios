import Foundation
import ManyakCommon
import ManyakNetwork
import ManyakTesting
import Synchronization

@testable import ManyakAuth

/// 정리 단계와 서버 요청이 불린 순서입니다.
final class EventLog: Sendable {
    private let events = Mutex<[String]>([])

    var all: [String] {
        events.withLock { $0 }
    }

    func append(_ event: String) {
        events.withLock { $0.append(event) }
    }

    func count(of event: String) -> Int {
        all.filter { $0 == event }.count
    }

    func removeAll() {
        events.withLock { $0 = [] }
    }
}

/// 메모리에 저널 하나를 두는 대역입니다. 앞의 몇 번 쓰기를 실패시킬 수 있습니다.
final class FakeJournal: TerminationJournalStorage {
    private struct Box {
        var stored: TerminationJournalRead
        var failingWrites = 0
        var writes: [TerminationJournal] = []
    }

    private let box: Mutex<Box>

    init(_ stored: TerminationJournalRead = .absent) {
        box = Mutex(Box(stored: stored))
    }

    var stored: TerminationJournalRead {
        box.withLock { $0.stored }
    }

    var writes: [TerminationJournal] {
        box.withLock { $0.writes }
    }

    func failWrites(_ count: Int) {
        box.withLock { $0.failingWrites = count }
    }

    func read() -> TerminationJournalRead {
        box.withLock { $0.stored }
    }

    func write(_ journal: TerminationJournal) -> Bool {
        box.withLock { box in
            guard box.failingWrites == 0 else {
                box.failingWrites -= 1
                return false
            }
            box.stored = .found(journal)
            box.writes.append(journal)
            return true
        }
    }

    func delete() -> Bool {
        box.withLock { $0.stored = .absent }
        return true
    }
}

/// 회원 데이터 저장소 대역입니다. 앞의 몇 번 정리를 실패시킬 수 있습니다.
final class FakeUserStore: UserScopedStore {
    let storeName: String
    private let log: EventLog
    private let failures: Mutex<Int>

    init(_ name: String, log: EventLog, failures: Int = 0) {
        storeName = name
        self.log = log
        self.failures = Mutex(failures)
    }

    func clearUserData() async -> Bool {
        log.append("clear \(storeName)")
        return failures.withLock { failures in
            guard failures == 0 else {
                failures -= 1
                return false
            }
            return true
        }
    }
}

final class FakeProviderState: ProviderLocalState {
    private let log: EventLog
    private let failures: Mutex<Int>

    init(log: EventLog, failures: Int = 0) {
        self.log = log
        self.failures = Mutex(failures)
    }

    func clearLocalState() async -> Bool {
        log.append("clear providers")
        return failures.withLock { failures in
            guard failures == 0 else {
                failures -= 1
                return false
            }
            return true
        }
    }
}

actor FakeDeviceIdStore: DeviceIdReplacing {
    private(set) var value: String?
    private let log: EventLog

    init(_ value: String?, log: EventLog) {
        self.value = value
        self.log = log
    }

    func deviceId() -> String? {
        value
    }

    func replace(with newValue: String) -> Bool {
        log.append("replace device id")
        value = newValue
        return true
    }
}

/// 짧은 기다림은 바로 끝내고 길이만 남기는 시계입니다. 1초 이상은 취소될 때까지 끝나지 않아
/// 서버 로그아웃 한도가 응답보다 먼저 끝나지 않습니다.
final class InstantClock: AppClock {
    private let sleeps = Mutex<[Duration]>([])

    var recordedSleeps: [Duration] {
        sleeps.withLock { $0 }
    }

    func now() -> Date {
        Date(timeIntervalSince1970: 1_800_000_000)
    }

    func continuousNow() -> ContinuousClock.Instant {
        .now
    }

    func sleep(for duration: Duration) async throws(CancellationError) {
        guard duration >= .seconds(1) else {
            sleeps.withLock { $0.append(duration) }
            return
        }
        do {
            try await Task.sleep(for: .seconds(3600))
        } catch {
            throw CancellationError()
        }
    }
}

/// 시작 판정과 종료 정리를 대역으로 묶습니다. 서버는 로그아웃에 204로 답합니다.
struct TerminationHarness {
    let log = EventLog()
    let gate: SessionGate
    let storage: FakeTokenStorage
    let vault: SessionTokenVault
    let journal: FakeJournal
    let suites: UserDefaultsSuites
    let deviceIds: FakeDeviceIdStore
    let clock = InstantClock()
    let coordinator: SessionTerminationCoordinator
    /// 대역이 해제되면 세션이 무효가 되므로 잡아 둡니다.
    let stub: HTTPStub

    static let storedTokens = StoredTokens(
        accessToken: "access-1",
        refreshToken: "refresh-1",
        expiresIn: 1800,
        receivedAt: 1_800_000_000
    )

    init(
        tokens: TokenReadResult = .available(Self.storedTokens),
        journal: TerminationJournalRead = .absent,
        isInstalled: Bool = true,
        failingStore: Int = 0,
        failingProviders: Int = 0,
        logsSignOutPreparation: Bool = false
    ) {
        let log = log
        let clock = clock
        let gate = SessionGate(clock: clock)
        self.gate = gate
        storage = FakeTokenStorage(tokens)
        vault = SessionTokenVault(storage: storage)
        self.journal = FakeJournal(journal)
        let id = UUID().uuidString
        guard
            let suites = UserDefaultsSuites(deviceSuiteName: "test.device.\(id)", memberSuiteName: "test.member.\(id)")
        else { preconditionFailure("테스트 suite를 열지 못했습니다.") }
        self.suites = suites
        if isInstalled {
            suites.device.set(true, forKey: SessionTerminationCoordinator.installationKey)
        }
        deviceIds = FakeDeviceIdStore("device-old", log: log)
        stub = HTTPStub { request in
            if request.url?.path() == "/api/v1/auth/logout" {
                log.append("server logout \(refreshTokenSent(in: request) ?? "")")
            }
            return HTTPStub.Response(status: 204)
        }
        coordinator = SessionTerminationCoordinator(
            gate: gate,
            vault: vault,
            client: makeClient(stub),
            providers: FakeProviderState(log: log, failures: failingProviders),
            suites: suites,
            stores: [
                FakeUserStore("profile", log: log),
                FakeUserStore("consent", log: log, failures: failingStore),
            ],
            deviceIds: deviceIds,
            beginDeviceIdChange: { log.append("begin device id change") },
            setDeviceId: { log.append("set device id \($0)") },
            journal: self.journal,
            clock: clock,
            prepareUserSignOut: {
                guard logsSignOutPreparation else { return }
                let state = await gate.state
                log.append("prepare sign out while \(state)")
            }
        )
    }

    var isInstalled: Bool {
        suites.device.bool(forKey: SessionTerminationCoordinator.installationKey)
    }

    func start() async {
        await coordinator.start(whenProtectedDataAvailable: {})
    }

    /// 저장된 회원으로 시작하고 시작 판정이 남긴 기록을 지워 이후 정리만 봅니다.
    func startAsMember() async {
        await start()
        log.removeAll()
    }

    /// 마지막으로 남긴 저널입니다.
    var lastJournal: TerminationJournal? {
        journal.writes.last
    }
}
