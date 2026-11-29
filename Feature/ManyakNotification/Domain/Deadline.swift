import ManyakCommon
import Synchronization

/// `limit` 안에 끝나지 않으면 기다리지 않고 `nil`을 돌려주고 작업을 취소합니다.
///
/// 취소에 응하지 않는 SDK 호출도 종료를 붙잡지 않도록 작업이 끝나기를 기다리지 않습니다.
func withDeadline<T: Sendable>(
    _ limit: Duration,
    clock: any AppClock,
    _ operation: @escaping @Sendable () async -> T
) async -> T? {
    let resumed = Mutex(false)
    return await withCheckedContinuation { (continuation: CheckedContinuation<T?, Never>) in
        let finish: @Sendable (T?) -> Void = { value in
            let first = resumed.withLock { done in
                defer { done = true }
                return !done
            }
            if first { continuation.resume(returning: value) }
        }
        let timer = Mutex<Task<Void, Never>?>(nil)
        let work = Task {
            finish(await operation())
            timer.withLock { $0?.cancel() }
        }
        timer.withLock {
            $0 = Task {
                try? await clock.sleep(for: limit)
                finish(nil)
                work.cancel()
            }
        }
    }
}
