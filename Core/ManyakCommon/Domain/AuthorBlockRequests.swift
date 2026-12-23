/// 작성자 차단과 해제 요청을 화면 수명과 무관하게 끝까지 보내는 앱 수명 객체입니다. 앱 조립 객체가 한 번 만들어 넘깁니다.
///
/// 요청한 화면이 스택에서 빠져 Store가 사라져도 요청을 취소하지 않고, 성공하면 공개 스토리 목록에 알립니다.
/// 세션 종료만 `cancelAll()`로 진행 중 요청을 취소합니다.
@MainActor
public final class AuthorBlockRequests {
    public typealias Request = @Sendable () async throws(CancellationError) -> DomainResult<Void>

    /// 차단이나 해제에 성공했다는 알림입니다. 공개 스토리 목록이 구독합니다.
    public let changes: AuthorBlockChanges
    private var running: [UInt64: Task<DomainResult<Void>?, Never>] = [:]
    private var lastID: UInt64 = 0

    public nonisolated init(changes: AuthorBlockChanges = AuthorBlockChanges()) {
        self.changes = changes
    }

    /// 요청을 시작하고 끝날 때까지 기다립니다. 부른 쪽의 작업이 취소돼도 요청과 알림은 끝까지 갑니다.
    public func run(_ request: @escaping Request) async throws(CancellationError) -> DomainResult<Void> {
        lastID &+= 1
        let id = lastID
        let task = Task { [changes] () -> DomainResult<Void>? in
            let result = try? await request()
            self.running[id] = nil
            // 세션 종료로 취소한 뒤 돌아온 결과는 다음 세션의 목록과 화면에 닿지 않게 버립니다.
            guard let result, !Task.isCancelled else { return nil }
            if case .success = result { changes.notify() }
            return result
        }
        running[id] = task
        guard let result = await task.value else { throw CancellationError() }
        return result
    }

    /// 진행 중인 요청이 모두 끝날 때까지 기다립니다. 차단 목록이 해제가 반영되기 전의 응답을 받지 않게 조회 전에 부릅니다.
    public func waitForRunning() async {
        for task in running.values {
            _ = await task.value
        }
    }

    /// 세션 종료에서 부릅니다.
    public func cancelAll() {
        for task in running.values {
            task.cancel()
        }
    }
}
