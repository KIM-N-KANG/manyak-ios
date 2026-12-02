import Foundation
import ManyakCommon
import Synchronization

/// 채팅 요청이 성공한 뒤 목록 변경을 알리는 통로입니다. 앱에 하나만 두고 요청 계층과 목록 Store가 같은 인스턴스를 받습니다.
/// 가려진 탭의 목록도 받아 조용히 다시 읽습니다.
public final class ChatListChanges: ChatListChangeObserving {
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

    func notify() {
        let continuations = subscribers.withLock { Array($0.values) }
        for continuation in continuations { continuation.yield() }
    }
}
