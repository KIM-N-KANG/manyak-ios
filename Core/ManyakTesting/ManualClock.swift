import Foundation
import ManyakCommon
import Synchronization

/// 테스트가 직접 움직이는 시계입니다. `advance(by:)` 전에는 시각이 흐르지 않고 `sleep`도 끝나지 않습니다.
public final class ManualClock: AppClock {
    private struct Sleeper {
        let id: UInt64
        let deadline: Duration
        let continuation: CheckedContinuation<Void, any Error>
    }

    private struct Moment {
        var wallTime: Date
        var elapsed: Duration = .zero
        var sleepers: [Sleeper] = []
        var lastSleeperID: UInt64 = 0
    }

    private let origin = ContinuousClock.now
    private let moment: Mutex<Moment>

    public init(now: Date = Date(timeIntervalSince1970: 1_800_000_000)) {
        moment = Mutex(Moment(wallTime: now))
    }

    public func now() -> Date {
        moment.withLock { $0.wallTime }
    }

    public func continuousNow() -> ContinuousClock.Instant {
        origin.advanced(by: moment.withLock { $0.elapsed })
    }

    /// 아직 끝나지 않은 `sleep` 수입니다. 테스트가 대기 등록을 확인한 뒤 시각을 옮길 때 씁니다.
    public var pendingSleepCount: Int {
        moment.withLock { $0.sleepers.count }
    }

    public func sleep(for duration: Duration) async throws(CancellationError) {
        let id = moment.withLock { moment in
            moment.lastSleeperID &+= 1
            return moment.lastSleeperID
        }
        do {
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    let outcome: Result<Void, CancellationError>? = moment.withLock { moment in
                        // 취소 처리기가 등록보다 먼저 돌았으면 처리기는 이 대기를 찾지 못합니다.
                        if Task.isCancelled { return .failure(CancellationError()) }
                        if duration <= .zero { return .success(()) }
                        moment.sleepers.append(
                            Sleeper(id: id, deadline: moment.elapsed + duration, continuation: continuation)
                        )
                        return nil
                    }
                    if let outcome {
                        continuation.resume(with: outcome)
                    }
                }
            } onCancel: {
                let sleeper = moment.withLock { moment in
                    moment.sleepers.firstIndex { $0.id == id }.map { moment.sleepers.remove(at: $0) }
                }
                sleeper?.continuation.resume(throwing: CancellationError())
            }
        } catch {
            throw CancellationError()
        }
    }

    /// 벽시계와 단조 시계를 함께 옮기고 기한이 지난 `sleep`을 기한 순서대로 끝냅니다.
    public func advance(by duration: Duration) {
        let due = moment.withLock { moment in
            moment.elapsed += duration
            moment.wallTime = moment.wallTime.addingTimeInterval(duration.timeInterval)
            let due = moment.sleepers.filter { $0.deadline <= moment.elapsed }
            moment.sleepers.removeAll { $0.deadline <= moment.elapsed }
            return due.sorted { $0.deadline < $1.deadline }
        }
        for sleeper in due {
            sleeper.continuation.resume()
        }
    }

    /// 사용자가 기기 시각을 바꾼 것처럼 벽시계만 바꿉니다. 단조 시계와 `sleep`은 영향을 받지 않습니다.
    public func setWallTime(_ date: Date) {
        moment.withLock { $0.wallTime = date }
    }
}

extension Duration {
    fileprivate var timeInterval: TimeInterval {
        TimeInterval(components.seconds) + TimeInterval(components.attoseconds) / 1e18
    }
}
