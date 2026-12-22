import Foundation
import Synchronization

/// 작성자를 차단하거나 해제한 뒤 공개 스토리 목록에 알리는 통로입니다. 앱에 하나만 두고 요청 계층과 목록 Store가 같은
/// 인스턴스를 받습니다.
///
/// 목록 응답에는 작성자를 식별할 값이 없어 누가 바뀌었는지 싣지 않습니다. 받은 목록은 서버에서 다시 읽습니다.
public final class AuthorBlockChanges: Sendable {
    private let subscribers = Mutex<[UUID: AsyncStream<Void>.Continuation]>([:])

    public init() {}

    public func changes() -> AsyncStream<Void> {
        // 목록은 변경 횟수가 아니라 마지막 상태만 필요해 밀린 신호는 하나로 합칩니다.
        let (stream, continuation) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        let id = UUID()
        subscribers.withLock { $0[id] = continuation }
        continuation.onTermination = { [weak self] _ in
            self?.subscribers.withLock { $0[id] = nil }
        }
        return stream
    }

    /// 서버가 차단이나 해제를 확인한 뒤에만 부릅니다.
    public func notify() {
        let continuations = subscribers.withLock { Array($0.values) }
        for continuation in continuations { continuation.yield() }
    }
}
