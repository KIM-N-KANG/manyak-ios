import Foundation
import ManyakCommon
import Synchronization

/// 생성 하나를 끝까지 따라간 결과입니다.
public enum ChatFollowResult: Equatable, Sendable {
    case completed
    /// 서버가 `error`로 끝냈습니다.
    case failed
    /// 첫 연결이 열리지 못했습니다. 상태가 있으면 함께 넘깁니다.
    case rejected(status: Int?)
    /// 서버 결과를 알 수 없습니다. 상세로 판정합니다.
    case unknown
}

/// 한 라운드의 생성 따라가기입니다. 첫 연결(또는 아는 생성 ID)에서 시작해 끝 이벤트까지 받고,
/// 끊기면 첫 재연결 포함 최대 4회를 즉시, 1초, 2초, 4초 뒤에 다시 붙습니다.
public struct ChatGenerationFollower: Sendable {
    /// 재연결 차례마다 기다리는 시간입니다. 첫 재연결은 즉시입니다.
    static let reconnectDelays: [Duration] = [.zero, .seconds(1), .seconds(2), .seconds(4)]

    let chatId: String
    let streams: any ChatGenerationStreaming
    let details: any ChatDetailSource
    let clock: any AppClock

    public init(
        chatId: String,
        streams: any ChatGenerationStreaming,
        details: any ChatDetailSource,
        clock: any AppClock
    ) {
        self.chatId = chatId
        self.streams = streams
        self.details = details
        self.clock = clock
    }

    /// - Parameters:
    ///   - first: 첫 연결 요청입니다. `nil`이면 아는 생성 ID나 상세로 이어받기부터 시작합니다.
    ///   - knownGenerationId: 이미 아는 생성 ID입니다.
    /// - Returns: 결과와 마지막으로 따라간 생성 ID입니다. 확인 단계가 같은 생성인지 가리는 데 씁니다.
    public func follow(
        first: ChatStreamRequest?,
        knownGenerationId: String?,
        onEvent: @escaping @Sendable (ChatStreamEvent) async -> Void
    ) async throws(CancellationError) -> (result: ChatFollowResult, generationId: String?) {
        var knownId = knownGenerationId
        var followedId = knownGenerationId
        if let first {
            let (end, startedId) = try await connect(first, onEvent: onEvent)
            if let startedId { (knownId, followedId) = (startedId, startedId) }
            switch end {
            case .completed: return (.completed, followedId)
            case .failed: return (.failed, followedId)
            case .rejected(let status, _): return (.rejected(status: status), followedId)
            // 응답 전 네트워크 실패는 서버가 받았는지 몰라 상세로 판정합니다.
            case .unreachable: return (.unknown, followedId)
            case .dropped: break
            }
        }
        for delay in Self.reconnectDelays {
            if delay > .zero { try await clock.sleep(for: delay) }
            let id: String
            switch try await target(knownId) {
            case .id(let found): id = found
            // 상세에 진행 중 생성이 없으면 끝난 것입니다. 결과는 확인 단계가 상세로 판정합니다.
            case .finished: return (.unknown, followedId)
            // 상세를 못 읽은 것을 생성이 끝난 것으로 보지 않고 다음 차례로 넘깁니다.
            case .unavailable: continue
            }
            followedId = id
            let (end, startedId) = try await connect(.reconnect(generationId: id), onEvent: onEvent)
            // 직전 연결에서 생성 ID를 받지 못했으면 다음 차례는 상세로 찾습니다.
            knownId = startedId
            if end == .completed { return (.completed, followedId) }
            if end == .failed { return (.failed, followedId) }
        }
        return (.unknown, followedId)
    }

    private enum Target {
        case id(String)
        case finished
        case unavailable
    }

    /// 다시 붙을 생성입니다. 아는 ID가 있으면 그것, 없으면 상세의 진행 중 생성입니다.
    private func target(_ knownId: String?) async throws(CancellationError) -> Target {
        if let knownId { return .id(knownId) }
        switch try await details.chatDetail(id: chatId) {
        case .success(let detail): return detail.generatingTurn?.generationId.map(Target.id) ?? .finished
        case .failure: return .unavailable
        }
    }

    private func connect(
        _ request: ChatStreamRequest,
        onEvent: @escaping @Sendable (ChatStreamEvent) async -> Void
    ) async throws(CancellationError) -> (ChatStreamEnd, String?) {
        let seen = StartedId()
        let end = try await streams.stream(chatId: chatId, request) { event in
            if case .started(let id) = event, let id { seen.set(id) }
            await onEvent(event)
        }
        return (end, seen.value)
    }
}

/// 한 연결에서 받은 생성 ID입니다. 이벤트를 넘기는 작업과 결과를 읽는 작업이 함께 봅니다.
private final class StartedId: Sendable {
    private let id = Mutex<String?>(nil)

    var value: String? {
        id.withLock { $0 }
    }

    func set(_ value: String) {
        id.withLock { $0 = value }
    }
}
