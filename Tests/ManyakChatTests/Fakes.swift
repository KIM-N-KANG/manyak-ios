import ManyakAnalytics
import ManyakCommon
import ManyakTesting
import Synchronization

@testable import ManyakChat

final class AnalyticsLog: AnalyticsTracking {
    private let tracked = Mutex<[AnalyticsEvent]>([])

    var names: [String] {
        tracked.withLock { $0.map(\.name) }
    }

    func track(_ event: AnalyticsEvent) {
        tracked.withLock { $0.append(event) }
    }
}

/// 상세 조회 대역입니다. 결과는 `calls.resolve(_:)`로 줍니다.
final class FakeChatDetails: ChatDetailSource {
    let calls = PendingCalls<ChatDetail>()

    func chatDetail(id: String) async throws(CancellationError) -> DomainResult<ChatDetail> {
        try await calls.call()
    }
}

/// 모델 목록 대역입니다. 따로 정하지 않으면 바로 빈 목록을 돌려줍니다.
final class FakeChatModels: ChatModelSource {
    private let result: Mutex<DomainResult<[ChatModel]>>

    init(_ result: DomainResult<[ChatModel]> = .success([])) {
        self.result = Mutex(result)
    }

    func chatModels() async throws(CancellationError) -> DomainResult<[ChatModel]> {
        result.withLock { $0 }
    }
}

func chatDetail(
    turns: [ChatTurn] = [],
    prologue: String = "프롤로그",
    storyTitle: String? = "스토리",
    generating: GeneratingTurn? = nil
) -> ChatDetail {
    ChatDetail(
        id: "chat-1",
        storyId: storyTitle == nil ? nil : "story-1",
        storyTitle: storyTitle,
        prologue: prologue,
        turns: turns,
        suggestedInputs: ["처음 추천"],
        generatingTurn: generating,
        model: "LITE",
        longResponse: false
    )
}

func turn(_ id: Int64, ending: String? = nil) -> ChatTurn {
    ChatTurn(id: id, userInput: "입력 \(id)", aiOutput: "응답 \(id)", choices: ["선택 \(id)"], reachedEnding: ending)
}

/// 기기 설정 대역입니다. 저장한 값을 메모리에만 둡니다.
final class FakeChatPreferences: ChatDevicePreferences {
    private struct Values {
        var mode: ChatInputMode
        var choices: Bool
        var image: Bool
    }

    private let values: Mutex<Values>

    init(inputMode: ChatInputMode = .block, choicesEnabled: Bool = true, realtimeImageEnabled: Bool = false) {
        values = Mutex(Values(mode: inputMode, choices: choicesEnabled, image: realtimeImageEnabled))
    }

    var inputMode: ChatInputMode { values.withLock { $0.mode } }
    func setInputMode(_ mode: ChatInputMode) { values.withLock { $0.mode = mode } }
    var choicesEnabled: Bool { values.withLock { $0.choices } }
    func setChoicesEnabled(_ enabled: Bool) { values.withLock { $0.choices = enabled } }
    var realtimeImageEnabled: Bool { values.withLock { $0.image } }
    func setRealtimeImageEnabled(_ enabled: Bool) { values.withLock { $0.image = enabled } }
}

/// Store가 내보낸 Effect를 도착 순서대로 모읍니다.
@MainActor
final class CollectedEffects<Effect: Sendable> {
    private(set) var received: [Effect] = []

    init(_ effects: AsyncStream<Effect>) {
        Task { [weak self] in
            for await effect in effects {
                self?.received.append(effect)
            }
        }
    }
}

/// 생성 스트림 대역입니다. 받은 요청을 남기고, 테스트가 `emit(_:)`으로 이벤트를 흘린 뒤 `calls.resolve(_:)`로 끝을 줍니다.
final class FakeStreams: ChatGenerationStreaming {
    let calls = PendingCalls<ChatStreamEnd>()
    private let state = Mutex<(requests: [ChatStreamRequest], onEvent: (@Sendable (ChatStreamEvent) async -> Void)?)>(
        ([], nil)
    )

    var requests: [ChatStreamRequest] {
        state.withLock { $0.requests }
    }

    func stream(
        chatId: String,
        _ request: ChatStreamRequest,
        onEvent: @escaping @Sendable (ChatStreamEvent) async -> Void
    ) async throws(CancellationError) -> ChatStreamEnd {
        state.withLock {
            $0.requests.append(request)
            $0.onEvent = onEvent
        }
        switch try await calls.call() {
        case .success(let end): return end
        case .failure: return .dropped
        }
    }

    func emit(_ event: ChatStreamEvent) async {
        let onEvent = state.withLock { $0.onEvent }
        await onEvent?(event)
    }
}

/// 추천 생성 대역입니다.
final class FakeChoices: ChatChoicesGenerating {
    let calls = PendingCalls<Void>()

    func generateChoices(chatId: String, turnId: Int64) async throws(CancellationError) -> DomainResult<Void> {
        try await calls.call()
    }
}
