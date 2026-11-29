import ManyakAuth
import ManyakCommon

/// 이 기기의 FCM 등록 토큰을 회원 세션에 등록합니다. 앱에 하나만 둡니다.
///
/// 회원 세션과 필수 동의가 준비된 동안(`open`부터 `close`까지)만 등록합니다. 등록, 토큰 갱신과 포그라운드 재시도는
/// 한 줄로 이어서 실행합니다. 같은 세션 세대에서 성공한 같은 토큰은 다시 보내지 않고, 실패는 저장해 두지 않고
/// 다음 포그라운드 복귀, 다음 실행 또는 토큰 갱신에서 다시 시도합니다.
@MainActor
public final class PushTokenRegistrar {
    /// 사용자 로그아웃의 서버 삭제를 기다리는 한도입니다. 진행 중 등록의 대기와 토큰 조회를 합친 시간입니다.
    static let deleteTimeout: Duration = .seconds(3)

    private let tokens: any PushTokenProviding
    private let api: any PushTokenRequesting
    private let gate: SessionGate
    private let clock: any AppClock
    private let pendingDeletion: DeviceTokenDeletionRecord
    private var isOpen = false
    private var registered: (work: SessionWork, token: String)?
    /// 서버가 400으로 거절한 토큰입니다. 같은 토큰은 다시 보내지 않습니다.
    private var rejectedToken: String?
    /// 진행 중인 등록 하나입니다. 그사이 온 계기는 `needsRerun`으로 합쳐 끝난 뒤 한 번 더 돕니다.
    private var running: Task<Void, Never>?
    private var runningID = 0
    private var needsRerun = false

    public convenience init(
        tokens: any PushTokenProviding,
        api: PushTokenAPI,
        gate: SessionGate,
        clock: any AppClock,
        pendingDeletion: DeviceTokenDeletionRecord
    ) {
        self.init(tokens: tokens, requests: api, gate: gate, clock: clock, pendingDeletion: pendingDeletion)
    }

    init(
        tokens: any PushTokenProviding,
        requests api: any PushTokenRequesting,
        gate: SessionGate,
        clock: any AppClock,
        pendingDeletion: DeviceTokenDeletionRecord
    ) {
        self.tokens = tokens
        self.api = api
        self.gate = gate
        self.clock = clock
        self.pendingDeletion = pendingDeletion
    }

    /// 회원 세션과 필수 동의가 준비됐습니다. 메인 셸이 나타날 때 부릅니다.
    public func open() {
        isOpen = true
        schedule()
    }

    /// 포그라운드 복귀입니다. 실패한 등록을 다시 시도합니다.
    public func retry() {
        schedule()
    }

    /// 세션 종료가 시작됐습니다. 새 등록을 막고 진행 중 등록을 취소합니다. 다음 회원은 처음부터 등록합니다.
    public func close() {
        isOpen = false
        running?.cancel()
        running = nil
        needsRerun = false
        registered = nil
        rejectedToken = nil
    }

    /// 토큰이 생기거나 바뀌면 다시 등록합니다. 앱 수명 동안 돕니다.
    public func observeTokenUpdates() async {
        for await _ in tokens.tokenUpdates() {
            schedule()
        }
    }

    /// 사용자 로그아웃에서 세션 종료를 시작하기 전에 부릅니다. 등록을 닫고 지금의 FCM 토큰을 서버에서 지웁니다.
    ///
    /// 이번 실행에서 등록이 성공했는지와 관계없이 시도합니다. 전부 3초 안에 끝나지 않으면 기다리지 않고 돌아오며
    /// 실패해도 로그아웃을 막지 않습니다. 남은 토큰은 다음 정리 단계가 기기에서 지웁니다.
    public func closeAndDeleteServerToken() async {
        let previous = running
        close()
        _ = await withDeadline(Self.deleteTimeout, clock: clock) { [tokens, api] in
            await previous?.value
            guard let token = await tokens.currentToken() else { return }
            _ = try? await api.delete(token)
        }
    }

    private func schedule() {
        guard isOpen else { return }
        guard running == nil else {
            needsRerun = true
            return
        }
        runningID += 1
        let id = runningID
        running = Task {
            repeat {
                needsRerun = false
                await registerIfNeeded()
            } while needsRerun && isOpen && !Task.isCancelled
            if runningID == id { running = nil }
        }
    }

    private func registerIfNeeded() async {
        guard isOpen, let token = await tokens.currentToken(), isOpen, !Task.isCancelled,
            token != rejectedToken, let work = await gate.begin()
        else { return }
        if let registered, registered.work == work, registered.token == token { return }
        guard let result = try? await api.register(token), isOpen else { return }
        switch result {
        case .success:
            guard await gate.commit(work, { true }) != nil, isOpen else { return }
            registered = (work, token)
            pendingDeletion.clear()
        case .failure(.accountSuspended):
            await gate.requestTermination(.accountSuspended, for: work)
        case .failure(.server(status: 400, _, _)):
            rejectedToken = token
        case .failure:
            break
        }
    }
}
