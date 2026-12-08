import ManyakCommon
import Observation
import Synchronization

/// 호출마다 테스트가 결과를 정할 때까지 기다리는 대역의 응답 줄입니다.
///
/// 호출은 도착 순서대로 줄을 서고 `resolve(_:)`가 가장 먼저 온 호출에 결과를 줍니다.
/// 호출한 작업이 취소되면 그 호출은 줄에서 빠지고 `CancellationError`를 던집니다.
public final class PendingCalls<Value: Sendable>: Sendable {
    private struct Waiter {
        let id: UInt64
        let continuation: CheckedContinuation<DomainResult<Value>, any Error>
    }

    private struct Line {
        var waiters: [Waiter] = []
        var callCount = 0
        var lastID: UInt64 = 0
    }

    private let line = Mutex(Line())

    public init() {}

    /// 지금까지 들어온 호출 수입니다. 취소된 호출도 셉니다.
    public var callCount: Int {
        line.withLock { $0.callCount }
    }

    /// 결과를 기다리는 호출 수입니다.
    public var waitingCount: Int {
        line.withLock { $0.waiters.count }
    }

    /// 가장 먼저 온 호출에 결과를 줍니다. 기다리는 호출이 없으면 `false`입니다.
    @discardableResult
    public func resolve(_ result: DomainResult<Value>) -> Bool {
        let waiter = line.withLock { line in
            line.waiters.isEmpty ? nil : line.waiters.removeFirst()
        }
        waiter?.continuation.resume(returning: result)
        return waiter != nil
    }

    public func call() async throws(CancellationError) -> DomainResult<Value> {
        let id = line.withLock { line in
            line.callCount += 1
            line.lastID &+= 1
            return line.lastID
        }
        do {
            return try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    let cancelled = line.withLock { line in
                        // 취소 처리기가 등록보다 먼저 돌았으면 처리기는 이 호출을 찾지 못합니다.
                        if Task.isCancelled { return true }
                        line.waiters.append(Waiter(id: id, continuation: continuation))
                        return false
                    }
                    if cancelled {
                        continuation.resume(throwing: CancellationError())
                    }
                }
            } onCancel: {
                let waiter = line.withLock { line in
                    line.waiters.firstIndex { $0.id == id }.map { line.waiters.remove(at: $0) }
                }
                waiter?.continuation.resume(throwing: CancellationError())
            }
        } catch {
            throw CancellationError()
        }
    }
}

/// 출석 요청 대역입니다. 결과는 `calls.resolve(_:)`로 줍니다.
public struct FakeAttendanceClaimer: AttendanceClaimer {
    public let calls = PendingCalls<AttendanceResult>()

    public init() {}

    public func claimAttendance() async throws(CancellationError) -> DomainResult<AttendanceResult> {
        try await calls.call()
    }
}

/// 내역 조회 대역입니다. 받은 커서를 순서대로 남기고 결과는 `calls.resolve(_:)`로 줍니다.
public final class FakeCreditTransactionReader: CreditTransactionReader {
    public let calls = PendingCalls<CreditTransactionPage>()
    private let received = Mutex<[CreditHistoryCursor?]>([])

    public init() {}

    /// 호출마다 받은 커서입니다. 첫 페이지 요청은 `nil`입니다.
    public var cursors: [CreditHistoryCursor?] {
        received.withLock { $0 }
    }

    public func transactions(
        after cursor: CreditHistoryCursor?
    ) async throws(CancellationError)
        -> DomainResult<CreditTransactionPage>
    {
        received.withLock { $0.append(cursor) }
        return try await calls.call()
    }
}

/// 회원 정보의 잔액과 출석 여부 대역입니다. 다시 읽기가 성공하면 실제 저장소처럼 값을 바꿉니다.
@MainActor
@Observable
public final class FakeMemberCredit: MemberCreditAccess {
    public var memberCredit: MemberCredit?
    @ObservationIgnored public let refreshes = PendingCalls<MemberCredit>()

    public init(_ memberCredit: MemberCredit? = nil) {
        self.memberCredit = memberCredit
    }

    public func refreshMemberCredit() async throws(CancellationError) -> DomainResult<MemberCredit> {
        let result = try await refreshes.call()
        if case .success(let credit) = result {
            memberCredit = credit
        }
        return result
    }
}
