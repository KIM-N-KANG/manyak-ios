import Foundation
import ManyakCommon
import ManyakNetwork
import Synchronization

/// 채팅 생성 스트림 요청입니다. 응답 바이트를 직접 해석하며 서드파티 SSE 라이브러리를 쓰지 않습니다.
///
/// 연결 전체의 시간 상한은 두지 않고 새 바이트가 60초 동안 없을 때만 끊습니다. 일반 요청의 시간 설정은 건드리지 않습니다.
public struct ChatStreamAPI: ChatGenerationStreaming {
    /// 새 바이트를 기다리는 최대 시간입니다. 서버는 heartbeat를 보내지 않고 AI 이벤트 간격이 60초를 넘으면 스스로 끝냅니다.
    static let idleTimeout = Duration.seconds(60)

    private let client: AuthorizedHTTPClient
    private let clock: any AppClock

    public init(client: AuthorizedHTTPClient, clock: any AppClock) {
        self.client = client
        self.clock = clock
    }

    public func stream(
        chatId: String,
        _ request: ChatStreamRequest,
        onEvent: @escaping @Sendable (ChatStreamEvent) async -> Void
    ) async throws(CancellationError) -> ChatStreamEnd {
        let bytes: URLSession.AsyncBytes
        switch try await client.stream(request.httpRequest(chatId: chatId)) {
        case .success(let opened):
            bytes = opened
        case .failure(.network):
            return .unreachable
        case .failure(let error):
            return .rejected(status: error.streamStatus, error: error)
        }
        let task = bytes.task
        guard (task.response as? HTTPURLResponse)?.mimeType == "text/event-stream" else {
            task.cancel()
            return .rejected(status: nil, error: .serialization)
        }
        let idle = IdleWatch(start: clock.continuousNow())
        let watchdog = Task { [clock] in
            await Self.cancelWhenIdle(task, idle: idle, clock: clock)
        }
        // 끝 이벤트를 받았거나 끊겼으면 더 읽지 않고 연결을 닫습니다.
        defer {
            watchdog.cancel()
            task.cancel()
        }
        return try await read(bytes, idle: idle, onEvent: onEvent)
    }

    private func read(
        _ bytes: URLSession.AsyncBytes,
        idle: IdleWatch,
        onEvent: @Sendable (ChatStreamEvent) async -> Void
    ) async throws(CancellationError) -> ChatStreamEnd {
        var parser = ServerSentEventParser()
        do {
            for try await byte in bytes {
                idle.touch(clock.continuousNow())
                guard let event = parser.feed(byte) else { continue }
                switch DecodedChatStreamEvent(event) {
                case .event(let decoded): await onEvent(decoded)
                case .completed: return .completed
                case .failed: return .failed
                case .ignored: break
                }
            }
        } catch {
            // 무수신 감시가 연결을 끊었으면 끊김입니다. 화면 이탈이나 백그라운드가 끊었으면 실패로 바꾸지 않습니다.
            if idle.hasTimedOut { return .dropped }
            if Task.isCancelled { throw CancellationError() }
            return .dropped
        }
        if Task.isCancelled { throw CancellationError() }
        // 빈 줄 없이 끝난 덜 끝난 이벤트는 버리고 끊김으로 봅니다.
        return .dropped
    }

    /// 마지막 바이트에서 60초가 지나면 연결을 끊습니다. 그 사이 바이트가 오면 남은 시간만큼 다시 기다립니다.
    private static func cancelWhenIdle(_ task: URLSessionTask, idle: IdleWatch, clock: any AppClock) async {
        while true {
            let remaining = clock.continuousNow().duration(to: idle.lastActivity + idleTimeout)
            if remaining <= .zero {
                idle.markTimedOut()
                task.cancel()
                return
            }
            do {
                try await clock.sleep(for: remaining)
            } catch {
                return
            }
        }
    }
}

/// 마지막으로 바이트를 받은 시각과 무수신으로 끊었는지입니다. 읽기와 감시가 서로 다른 작업에서 봅니다.
private final class IdleWatch: Sendable {
    private struct State {
        var lastActivity: ContinuousClock.Instant
        var timedOut = false
    }

    private let state: Mutex<State>

    init(start: ContinuousClock.Instant) {
        state = Mutex(State(lastActivity: start))
    }

    var lastActivity: ContinuousClock.Instant {
        state.withLock { $0.lastActivity }
    }

    var hasTimedOut: Bool {
        state.withLock { $0.timedOut }
    }

    func touch(_ now: ContinuousClock.Instant) {
        state.withLock { $0.lastActivity = now }
    }

    func markTimedOut() {
        state.withLock { $0.timedOut = true }
    }
}
