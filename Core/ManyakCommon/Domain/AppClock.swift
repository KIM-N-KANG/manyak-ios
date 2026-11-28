import Foundation

/// 시각을 쓰는 코드는 이 시계를 주입받고 `Date()`나 `ContinuousClock.now`를 직접 읽지 않습니다.
public protocol AppClock: Sendable {
    /// 벽시계. 사용자가 기기 시각을 바꾸면 함께 바뀝니다.
    func now() -> Date
    /// 잠자기 중에도 증가하는 단조 시계. 같은 프로세스 안의 경과 시간에만 씁니다.
    func continuousNow() -> ContinuousClock.Instant
    /// 단조 시계 기준으로 기다립니다.
    func sleep(for duration: Duration) async throws(CancellationError)
}

public struct SystemClock: AppClock {
    public init() {}

    public func now() -> Date {
        Date()
    }

    public func continuousNow() -> ContinuousClock.Instant {
        .now
    }

    public func sleep(for duration: Duration) async throws(CancellationError) {
        do {
            try await Task.sleep(for: duration, clock: .continuous)
        } catch {
            // Task.sleep이 던지는 오류는 취소뿐입니다.
            throw CancellationError()
        }
    }
}
