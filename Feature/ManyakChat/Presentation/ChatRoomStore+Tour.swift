import Foundation
import ManyakAnalytics
import ManyakCommon

/// 첫 채팅 투어의 스텝입니다. 원시값은 분석의 `step_id`입니다.
public enum ChatTourStep: String, Sendable {
    /// 블럭 입력의 상황 추가와 대사 추가입니다.
    case addBlocks = "add-blocks"
    /// 일반 입력의 상황 추가입니다.
    case addEmphasis = "add-emphasis"
    case settings
    /// 입력이 비었을 때 추천 하나를 보내는 전송 버튼입니다.
    case randomSend = "random-send"

    /// 투어를 여는 순간의 입력 모드로 정한 스텝 순서입니다.
    static func steps(for mode: ChatInputMode) -> [ChatTourStep] {
        [mode == .block ? .addBlocks : .addEmphasis, .settings, .randomSend]
    }

    /// 스텝이 함께 강조하는 입력 영역 버튼입니다.
    var targets: [ChatTourTarget] {
        switch self {
        case .addBlocks: [.situation, .dialogue]
        case .addEmphasis: [.situation]
        case .settings: [.settings]
        case .randomSend: [.send]
        }
    }
}

/// 투어가 가리키는 입력 영역의 버튼입니다.
enum ChatTourTarget: Hashable, Sendable {
    case situation
    case dialogue
    case settings
    case send
}

public enum ChatTourIntent: Sendable {
    /// 화면이 대상이 보이는 스텝을 골라 보였습니다. 첫 스텝과 다음 스텝 모두 이 값으로 옵니다.
    case show(step: Int)
    /// 마지막 스텝의 완료이거나 보일 스텝이 남지 않았습니다.
    case complete
    /// 건너뛰기 버튼이나 VoiceOver의 뒤로 동작입니다.
    case skip
}

public enum ChatTourEvent: Sendable {
    /// 이 방에서는 투어를 열지 않습니다.
    case passed
    case opened([ChatTourStep])
    case stepShown(Int)
    case closed
}

public struct ChatTourState: Equatable, Sendable {
    public let steps: [ChatTourStep]
    /// 지금 보이는 스텝의 순번(0부터)입니다. 화면이 대상 자리를 재고 첫 스텝을 고르기 전에는 없습니다.
    public internal(set) var current: Int?
}

extension ChatRoomStore {
    /// 방이 열린 뒤 투어를 다시 판정하기까지 기다리는 시간입니다.
    static let tourOpenDelay: Duration = .milliseconds(200)

    /// 방을 연 뒤의 처음 사용 안내입니다. 턴이 없는 방에서 추천 안내를 보인 순간 기록하고 투어를 판정합니다.
    func prepareFirstChatGuides() async {
        await awaitDispatchedEvents()
        guard state.detail?.turns.isEmpty == true else {
            passTour()
            return
        }
        // 이어받는 동안은 추천 자리에 진행 표시가 있어 안내가 보이지 않습니다.
        let showsSuggestions = state.detail?.generatingTurn == nil && !state.isGenerating
        if showsSuggestions, state.suggestions.showsHint, state.suggestions.hasCandidate,
            !preferences.choicesHintSeen
        {
            preferences.markChoicesHintSeen()
        }
        guard tourUnseen, !isRunning(Work.tour) else { return }
        let clock = clock
        launch(Work.tour) { [weak self] _ throws(CancellationError) in
            try await clock.sleep(for: Self.tourOpenDelay)
            await self?.openTour()
        }
    }

    /// 기다리는 사이 보냈거나 생성이 시작됐거나 다른 시트가 열렸으면 이번 방에서는 열지 않습니다. 기록하지 않으므로
    /// 다음 새 채팅에서 다시 판정합니다. 열면 끝까지 보지 않고 나가도 다시 열지 않도록 그 순간 기록합니다.
    private func openTour() async {
        await awaitDispatchedEvents()
        // 기다리는 사이 외부 진입이 판정을 취소했으면 열지 않습니다.
        guard !Task.isCancelled, tourUnseen, state.tour == nil, state.content == .room,
            state.detail?.turns.isEmpty == true,
            !state.isGenerating, !isRunning(Work.generation), state.settings.sheet == nil, !state.hasOtherPresentation
        else {
            passTour()
            return
        }
        tourUnseen = false
        analytics.track(.chatTourShown(chatId: chatId))
        dispatch(.tour(.opened(ChatTourStep.steps(for: state.composer.mode))))
        preferences.markTourSeen()
    }

    private func passTour() {
        if state.isTourUndecided { dispatch(.tour(.passed)) }
    }

    func handleTour(_ intent: ChatTourIntent) async {
        await awaitDispatchedEvents()
        // 닫힌 뒤 늦게 온 조작은 버립니다.
        guard let tour = state.tour else { return }
        switch intent {
        case .show(let step):
            // 앞으로만 나아가 같은 스텝의 도달을 두 번 보내지 않습니다.
            guard tour.steps.indices.contains(step), step > tour.current ?? -1 else { return }
            analytics.track(.chatTourStepViewed(chatId: chatId, stepNumber: step, stepId: tour.steps[step].rawValue))
            dispatch(.tour(.stepShown(step)))
        case .complete:
            analytics.track(.chatTourCompleted(chatId: chatId))
            dispatch(.tour(.closed))
        case .skip:
            analytics.track(.chatTourSkipButtonClicked(chatId: chatId, stepNumber: tour.current ?? 0))
            dispatch(.tour(.closed))
        }
    }

    /// 외부 진입이 방 위를 걷습니다. 사용자가 고른 종료가 아니라 분석을 보내지 않고, 열기 전이면 이번 방에서는 열지 않습니다.
    func dismissTourForExternalEntry() {
        if isRunning(Work.tour) {
            cancel(Work.tour)
            passTour()
        }
        if state.tour != nil { dispatch(.tour(.closed)) }
    }

    nonisolated static func reduceTour(_ state: inout ChatRoomState, _ event: ChatTourEvent) {
        switch event {
        case .passed: state.isTourUndecided = false
        case .opened(let steps):
            state.tour = ChatTourState(steps: steps)
            state.isTourUndecided = false
        case .stepShown(let step): state.tour?.current = step
        case .closed: state.tour = nil
        }
    }
}

extension AnalyticsEvent {
    static func chatTourShown(chatId: String) -> AnalyticsEvent {
        AnalyticsEvent("client_chat_tour_shown", ["chat_id": .string(chatId)])
    }

    static func chatTourStepViewed(chatId: String, stepNumber: Int, stepId: String) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_chat_tourStep_viewed",
            ["chat_id": .string(chatId), "step_number": .int(stepNumber), "step_id": .string(stepId)]
        )
    }

    static func chatTourCompleted(chatId: String) -> AnalyticsEvent {
        AnalyticsEvent("client_chat_tour_completed", ["chat_id": .string(chatId)])
    }

    static func chatTourSkipButtonClicked(chatId: String, stepNumber: Int) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_chat_tourSkipButton_clicked",
            ["chat_id": .string(chatId), "step_number": .int(stepNumber)]
        )
    }
}
