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
    private let mode: Mutex<ChatInputMode>

    init(inputMode: ChatInputMode = .block) {
        mode = Mutex(inputMode)
    }

    var inputMode: ChatInputMode {
        mode.withLock { $0 }
    }

    func setInputMode(_ mode: ChatInputMode) {
        self.mode.withLock { $0 = mode }
    }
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
