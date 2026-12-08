import Foundation
import ManyakAnalytics
import ManyakCommon
import ManyakReport
import ManyakTesting
import Observation
import Synchronization

@testable import ManyakChat

final class AnalyticsLog: AnalyticsTracking {
    private let tracked = Mutex<[AnalyticsEvent]>([])

    var events: [AnalyticsEvent] {
        tracked.withLock { $0 }
    }

    var names: [String] {
        events.map(\.name)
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
/// 응답 설정 변경은 `settingsCalls`가 정하기 전까지 기다리고, 받은 변경을 `changes`에 남깁니다.
final class FakeChatModels: ChatModelSource {
    private let result: Mutex<DomainResult<[ChatModel]>>
    private let received = Mutex<[ChatSettingsChange]>([])
    let settingsCalls = PendingCalls<Void>()

    init(_ result: DomainResult<[ChatModel]> = .success([])) {
        self.result = Mutex(result)
    }

    var changes: [ChatSettingsChange] {
        received.withLock { $0 }
    }

    func chatModels() async throws(CancellationError) -> DomainResult<[ChatModel]> {
        result.withLock { $0 }
    }

    func changeSettings(
        chatId: String,
        _ change: ChatSettingsChange
    ) async throws(CancellationError)
        -> DomainResult<Void>
    {
        received.withLock { $0.append(change) }
        return try await settingsCalls.call()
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
        var completedTurns: Int
        var tourSeen: Bool
        var hintSeen: Bool
        var tourMarks = 0
        var hintMarks = 0
    }

    private let values: Mutex<Values>

    /// - Parameters:
    ///   - completedTurns: 기기에 이미 쌓인 정상 이어쓰기 수입니다. `nil`이면 기록을 읽거나 저장하지 못합니다.
    ///   - tourSeen: 기본은 본 기기라 투어와 안내를 다루지 않는 테스트에 투어가 끼어들지 않습니다.
    init(
        inputMode: ChatInputMode = .block,
        choicesEnabled: Bool = true,
        realtimeImageEnabled: Bool = false,
        completedTurns: Int? = 0,
        tourSeen: Bool = true,
        choicesHintSeen: Bool = true
    ) {
        values = Mutex(
            Values(
                mode: inputMode,
                choices: choicesEnabled,
                image: realtimeImageEnabled,
                completedTurns: completedTurns ?? -1,
                tourSeen: tourSeen,
                hintSeen: choicesHintSeen
            )
        )
    }

    var tourSeen: Bool { values.withLock { $0.tourSeen } }
    func markTourSeen() {
        values.withLock {
            $0.tourSeen = true
            $0.tourMarks += 1
        }
    }
    var choicesHintSeen: Bool { values.withLock { $0.hintSeen } }
    func markChoicesHintSeen() {
        values.withLock {
            $0.hintSeen = true
            $0.hintMarks += 1
        }
    }
    /// 기록한 횟수입니다.
    var tourMarks: Int { values.withLock { $0.tourMarks } }
    var hintMarks: Int { values.withLock { $0.hintMarks } }

    var inputMode: ChatInputMode { values.withLock { $0.mode } }
    func setInputMode(_ mode: ChatInputMode) { values.withLock { $0.mode = mode } }
    var choicesEnabled: Bool { values.withLock { $0.choices } }
    func setChoicesEnabled(_ enabled: Bool) { values.withLock { $0.choices = enabled } }
    var realtimeImageEnabled: Bool { values.withLock { $0.image } }
    func setRealtimeImageEnabled(_ enabled: Bool) { values.withLock { $0.image = enabled } }
    var completedTurns: Int { values.withLock { $0.completedTurns } }
    func recordCompletedTurn() -> Int? {
        values.withLock { values in
            guard values.completedTurns >= 0 else { return nil }
            values.completedTurns = min(values.completedTurns + 1, 3)
            return values.completedTurns
        }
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

/// 채팅 메뉴의 서버 요청 대역입니다. 결과는 각 `calls.resolve(_:)`로 줍니다.
final class FakeChatMenuActions: ChatMenuActions, ChatStarter {
    let deletes = PendingCalls<Void>()
    let shares = PendingCalls<String>()
    let starts = PendingCalls<String>()
    let forks = PendingCalls<String>()
    private let started = Mutex<[String]>([])
    private let forked = Mutex<[Int64]>([])

    /// 새 채팅을 만든 스토리입니다.
    var startedStoryIds: [String] {
        started.withLock { $0 }
    }

    func deleteChat(id: String) async throws(CancellationError) -> DomainResult<Void> {
        try await deletes.call()
    }

    func createShare(chatId: String) async throws(CancellationError) -> DomainResult<String> {
        try await shares.call()
    }

    /// 포크를 요청한 턴입니다.
    var forkedTurnIds: [Int64] {
        forked.withLock { $0 }
    }

    func forkChat(chatId: String, turnId: Int64) async throws(CancellationError) -> DomainResult<String> {
        forked.withLock { $0.append(turnId) }
        return try await forks.call()
    }

    func startChat(
        storyId: String,
        startSettingId: String?,
        personaId: String?
    ) async throws(CancellationError) -> DomainResult<String> {
        // 기본 시작 설정과 기본 주인공이라 두 값은 보내지 않습니다.
        precondition(startSettingId == nil && personaId == nil)
        started.withLock { $0.append(storyId) }
        return try await starts.call()
    }
}

/// 채팅방 메뉴와 이프 부족 시트가 쓰는 대역 묶음입니다.
@MainActor
final class ChatMenuFakes {
    let actions = FakeChatMenuActions()
    let attendance = FakeAttendanceClaimer()
    let transactions = FakeCreditTransactionReader()
    let reports = FakeStoryReports()
    let webURL: URL?

    init(webURL: URL? = URL(string: "https://manyak.app")) {
        self.webURL = webURL
    }

    var services: ChatRoomMenuServices {
        ChatRoomMenuServices(
            actions: actions,
            starter: actions,
            attendance: attendance,
            transactions: transactions,
            reports: StoryReportSubmitter(
                reports: reports,
                analytics: AnalyticsLog(),
                crashes: NoCrashes(),
                showToast: { _ in }
            ),
            webURL: webURL
        )
    }
}

final class FakeStoryReports: StoryReporting {
    let calls = PendingCalls<Void>()

    func report(_ submission: StoryReportSubmission) async throws(CancellationError) -> DomainResult<Void> {
        try await calls.call()
    }
}

struct NoCrashes: CrashReporting {
    func setCrashKeys(_ keys: CrashKeys) {}
    func recordNonFatal(_ error: DomainError) {}
}

/// 다시 읽기가 곧바로 끝나는 회원 잔액입니다. 진입이 시작한 다시 읽기를 기다리지 않는 테스트가 씁니다.
@Observable
final class StubMemberCredit: MemberCreditAccess {
    var memberCredit: MemberCredit?

    init(_ memberCredit: MemberCredit? = nil) {
        self.memberCredit = memberCredit
    }

    func refreshMemberCredit() async throws(CancellationError) -> DomainResult<MemberCredit> {
        memberCredit.map { .success($0) } ?? .failure(.unknown)
    }
}
