import Foundation
import ManyakCommon
import ManyakNetwork

/// 종료 정리가 지우는 제공자 SDK의 로컬 로그인 상태입니다. 앱 타깃이 제공자 SDK로 구현하고 테스트는 대역을 넘깁니다.
public protocol ProviderLocalState: Sendable {
    func clearLocalState() async -> Bool
}

/// 종료 정리가 새 값으로 바꾸는 기기 ID입니다. 테스트는 대역을 넘깁니다.
protocol DeviceIdReplacing: DeviceIdAccess {
    func replace(with newValue: String) async -> Bool
}

extension DeviceIdStore: DeviceIdReplacing {}

/// 앱 시작의 세션 판정과 모든 세션 종료를 맡습니다. 앱 조립 객체가 하나만 만듭니다.
///
/// 사용자 로그아웃, 동의 거절, 재발급 거절, 토큰 손상과 재설치 판정이 모두 이 한 곳으로 들어옵니다.
/// 정리는 저널을 남긴 뒤 장벽을 닫고 토큰, 등록 배열, 제공자 SDK와 기기 ID 순으로 지웁니다. 필수 단계는 세 번까지 시도하고
/// 끝내 실패하면 저널을 남긴 채 `cleanupFailed`를 공개해 새 로그인을 막습니다. 프로세스가 중간에 끝나면 다음 시작이
/// 저널의 마지막 단계 다음부터 같은 기기 ID 후보로 이어 갑니다. 모든 단계는 여러 번 실행해도 결과가 같습니다.
public actor SessionTerminationCoordinator {
    /// 종료 한 번의 내용입니다. 정리가 실패하면 재시도 화면이 같은 내용으로 다시 시작합니다.
    private struct Termination: Sendable {
        /// 정리가 끝난 뒤 로그인 화면에 보일 안내입니다. 재개한 정리는 안내하지 않습니다.
        var notice: SessionEndNotice?
        /// 재설치 판정에서 시작했습니다. 저널을 남긴 뒤 설치 표시를 기록합니다.
        var recordsInstallation = false
    }

    private let gate: SessionGate
    private let vault: SessionTokenVault
    private let client: HTTPClient
    private let providers: any ProviderLocalState
    private let suites: UserDefaultsSuites
    private let stores: [any UserScopedStore]
    private let deviceIds: any DeviceIdReplacing
    private let beginDeviceIdChange: @Sendable () -> Void
    private let setDeviceId: @Sendable (String) -> Void
    private let journal: any TerminationJournalStorage
    private let clock: any AppClock

    private var running: Task<Void, Never>?
    /// 사용자 로그아웃만 Pending 공개 전에 부릅니다. 장벽 뒤에는 인증 요청을 보낼 수 없어 서버 정리를 여기서 합니다.
    private let prepareUserSignOut: @Sendable () async -> Void
    /// 재시도를 다 쓰고 멈춘 종료입니다. 정리 실패 화면의 재시도가 이어 갑니다.
    private var failed: Termination?
    private var hasStarted = false

    /// 기기의 설치 표시입니다. 키는 출시 뒤 바꾸지 않습니다. 바꾸면 모든 기존 설치가 재설치로 판정되어 로그아웃됩니다.
    static let installationKey = "session.installationRecorded"
    /// 필수 단계의 시도 사이 간격입니다. 세 번 시도합니다.
    static let stepRetryDelays: [Duration] = [.milliseconds(200), .milliseconds(400)]
    /// 시작할 때 토큰 읽기가 실패하면 다시 읽는 간격입니다. 세 번 읽습니다.
    static let startReadRetryDelays: [Duration] = [.milliseconds(100), .milliseconds(200)]
    /// 서버 로그아웃을 기다리는 한도입니다. 실패해도 정리는 이어 가므로 느린 네트워크가 시작 화면을 오래 붙잡지 않게 합니다.
    static let serverLogoutTimeout: Duration = .seconds(3)

    /// `stores`는 앱 타깃의 등록 배열입니다. 회원 suite 정리도 여기에 넣습니다.
    /// `beginDeviceIdChange`는 분석 이벤트 발행을 막고 사용자 식별을 해제하며, `setDeviceId`는 새 기기 ID를 넣고 발행을 엽니다.
    /// `prepareUserSignOut`은 사용자 로그아웃에서만 정리 전에 부릅니다(푸시 토큰 서버 삭제). 스스로 시간 상한을 지켜야 합니다.
    public init(
        gate: SessionGate,
        vault: SessionTokenVault,
        client: HTTPClient,
        providers: any ProviderLocalState,
        suites: UserDefaultsSuites,
        stores: [any UserScopedStore],
        deviceIds: DeviceIdStore,
        beginDeviceIdChange: @escaping @Sendable () -> Void,
        setDeviceId: @escaping @Sendable (String) -> Void,
        clock: any AppClock,
        prepareUserSignOut: @escaping @Sendable () async -> Void = {}
    ) {
        self.init(
            gate: gate,
            vault: vault,
            client: client,
            providers: providers,
            suites: suites,
            stores: stores,
            deviceIds: deviceIds as any DeviceIdReplacing,
            beginDeviceIdChange: beginDeviceIdChange,
            setDeviceId: setDeviceId,
            journal: TerminationJournalFile(fileURL: TerminationJournalFile.defaultFileURL),
            clock: clock,
            prepareUserSignOut: prepareUserSignOut
        )
    }

    init(
        gate: SessionGate,
        vault: SessionTokenVault,
        client: HTTPClient,
        providers: any ProviderLocalState,
        suites: UserDefaultsSuites,
        stores: [any UserScopedStore],
        deviceIds: any DeviceIdReplacing,
        beginDeviceIdChange: @escaping @Sendable () -> Void,
        setDeviceId: @escaping @Sendable (String) -> Void,
        journal: any TerminationJournalStorage,
        clock: any AppClock,
        prepareUserSignOut: @escaping @Sendable () async -> Void = {}
    ) {
        self.gate = gate
        self.vault = vault
        self.client = client
        self.providers = providers
        self.suites = suites
        self.stores = stores
        self.deviceIds = deviceIds
        self.beginDeviceIdChange = beginDeviceIdChange
        self.setDeviceId = setDeviceId
        self.journal = journal
        self.clock = clock
        self.prepareUserSignOut = prepareUserSignOut
    }

    // MARK: 시작

    /// 앱 시작의 세션 판정입니다. 앱 수명 동안 한 번만 부르며 두 번째 호출은 아무것도 하지 않습니다.
    ///
    /// 첫 잠금 해제 전에는 UserDefaults가 비어 보이고 Keychain을 읽지 못해 기존 설치를 재설치로 오인하므로
    /// `protectedData`가 돌아올 때까지 판정하지 않고 `pending`을 둡니다.
    public func start(whenProtectedDataAvailable protectedData: @Sendable () async -> Void) async {
        guard !hasStarted else { return }
        hasStarted = true
        await protectedData()
        if let deviceId = await deviceIds.deviceId() {
            // 이전 실행이 남긴 분석 사용자를 지우고 첫 요청과 이벤트 전에 앱 소유 기기 ID를 넣습니다.
            beginDeviceIdChange()
            setDeviceId(deviceId)
        }
        switch journal.read() {
        case .found, .damaged:
            await terminate(Termination())
            return
        case .absent:
            break
        }
        guard suites.device.bool(forKey: Self.installationKey) else {
            await startFirstInstallation()
            return
        }
        switch await readStoredTokens() {
        case .absent:
            // 기기 백업에서 복원한 기기에는 토큰 없이 이전 회원 suite가 따라옵니다.
            // 지우지 못해도 토큰이 없는 한 다음 시작이 같은 정리를 다시 하므로 게스트의 시작을 막지 않습니다.
            _ = await suites.memberCleanup.clearUserData()
            await gate.publish(.guest(notice: nil))
        case .available:
            await gate.publish(.member)
        case .corrupt, .unreadable:
            await terminate(Termination(notice: .reauthenticationRequired))
        }
    }

    /// 재발급 거절과 토큰 손상의 종료 요청을 받아 정리합니다. 앱 수명 동안 돌며 `start` 뒤에 한 번만 부릅니다.
    public func observeTerminationRequests() async {
        for await request in gate.terminationRequests {
            // 장벽을 닫은 뒤 늦게 읽은 이전 세대의 요청으로 다음 회원을 끝내지 않습니다.
            guard await gate.isPending(request) else { continue }
            await terminate(Termination(notice: request.notice))
        }
    }

    /// 앱을 지운 뒤 다시 설치한 첫 실행에서는 Keychain에 남은 이전 세션을 되살리지 않습니다.
    private func startFirstInstallation() async {
        guard vault.read() == .absent else {
            await terminate(Termination(recordsInstallation: true))
            return
        }
        suites.device.set(true, forKey: Self.installationKey)
        await gate.publish(.guest(notice: nil))
    }

    /// 읽기 실패는 첫 잠금 해제 직후처럼 일시적일 수 있어 세 번까지 읽습니다.
    private func readStoredTokens() async -> VaultRead {
        var read = vault.read()
        for delay in Self.startReadRetryDelays where read == .unreadable {
            try? await clock.sleep(for: delay)
            read = vault.read()
        }
        return read
    }

    // MARK: 종료

    /// 회원의 로그아웃입니다. 정리가 끝나면 안내 없이 게스트가 됩니다. 이미 정리 중이면 그 정리를 기다립니다.
    /// 정리를 시작하기 전에 `prepareUserSignOut`을 부릅니다.
    public func signOut() async {
        if running == nil {
            await prepareUserSignOut()
        }
        await terminate(Termination())
    }

    /// 서버가 회원 탈퇴를 확인한 뒤의 종료입니다. 서버가 탈퇴 처리에서 회원의 푸시 토큰을 모두 지우므로
    /// 사용자 로그아웃과 달리 `prepareUserSignOut`을 부르지 않습니다.
    public func signOutAfterWithdrawal() async {
        await terminate(Termination())
    }

    /// 정리 실패 화면의 재시도입니다. 저널이 남아 있으면 마지막 단계 다음부터, 없으면 저널 기록부터 다시 합니다.
    public func retryCleanup() async {
        guard let failed else { return }
        await terminate(failed)
    }

    /// 진행 중인 정리가 있으면 새로 시작하지 않고 끝나기를 기다립니다. 그 정리가 세션을 끝냅니다.
    private func terminate(_ termination: Termination) async {
        if let running {
            await running.value
            return
        }
        let task = Task { await self.perform(termination) }
        running = task
        await task.value
        running = nil
    }

    private func perform(_ termination: Termination) async {
        failed = nil
        // 루트가 바로 시작 화면으로 바뀌어 정리 중인 회원 화면을 조작하지 못하게 합니다.
        await gate.publish(.pending)
        var record: TerminationJournal
        switch journal.read() {
        case .found(let existing):
            record = existing
        case .absent, .damaged:
            let new = TerminationJournal(
                generation: await gate.currentGeneration,
                step: .recorded,
                deviceId: UUID().uuidString.lowercased()
            )
            // 재개 지점이 기기에 남지 않으면 지우는 단계를 시작하지 않습니다.
            guard await attempt({ [journal] in journal.write(new) }) else {
                await fail(termination)
                return
            }
            record = new
        }
        if termination.recordsInstallation {
            // 저널 뒤에 남겨야 중간에 끝난 실행이 다음 실행에서 저널로 이어 가거나 같은 판정을 반복합니다.
            suites.device.set(true, forKey: Self.installationKey)
        }
        await gate.closeBarrier()
        if record.step < .tokensCleared {
            await logOutOfServer()
        }
        for step in TerminationStep.allCases where step > record.step {
            var next = record
            next.step = step
            let checkpoint = next
            // 단계와 체크포인트 쓰기를 함께 다시 합니다. 단계는 여러 번 실행해도 결과가 같습니다.
            let succeeded = await attempt { [journal] in
                await self.run(step, newDeviceId: checkpoint.deviceId) && journal.write(checkpoint)
            }
            guard succeeded else {
                await fail(termination)
                return
            }
            record = next
        }
        guard await attempt({ [journal] in journal.delete() }) else {
            await fail(termination)
            return
        }
        await gate.reopen(notice: termination.notice)
    }

    private func run(_ step: TerminationStep, newDeviceId: String) async -> Bool {
        switch step {
        case .recorded:
            return true
        case .tokensCleared:
            return vault.clear()
        case .storesCleared:
            // 한 항목이 실패해도 나머지를 모두 실행합니다. 항목 사이 순서에 기대지 않습니다.
            var succeeded = true
            for store in stores {
                let cleared = await store.clearUserData()
                succeeded = succeeded && cleared
            }
            return succeeded
        case .providersCleared:
            return await providers.clearLocalState()
        case .deviceIdReplaced:
            beginDeviceIdChange()
            guard await deviceIds.replace(with: newDeviceId) else { return false }
            setDeviceId(newDeviceId)
            return true
        }
    }

    /// 서버의 refresh 토큰을 폐기합니다. 실패와 오프라인은 무시하고 다시 시도하지 않습니다.
    /// 저장하지 못한 새 토큰이 있으면 그 값으로 보냅니다. 서버는 그 토큰의 계열 전체를 폐기합니다.
    private func logOutOfServer() async {
        guard let refreshToken = vault.refreshTokenForServerLogout() else { return }
        let client = client
        let request = Task {
            _ = try? await client.send(HTTPRequest(.post, "auth/logout", body: LogoutBody(refreshToken: refreshToken)))
        }
        let timeout = Task { [clock] in
            try await clock.sleep(for: Self.serverLogoutTimeout)
            request.cancel()
        }
        await request.value
        timeout.cancel()
    }

    /// 세 번까지 시도합니다. 시도 사이에 200ms, 400ms를 기다립니다.
    private func attempt(_ operation: @Sendable () async -> Bool) async -> Bool {
        if await operation() { return true }
        for delay in Self.stepRetryDelays {
            try? await clock.sleep(for: delay)
            if await operation() { return true }
        }
        return false
    }

    private func fail(_ termination: Termination) async {
        failed = termination
        await gate.failCleanup()
    }
}

private struct LogoutBody: Encodable, Sendable {
    let refreshToken: String
}
