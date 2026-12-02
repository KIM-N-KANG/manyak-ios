import Foundation
import ManyakAnalytics
import ManyakCommon

/// 채팅 응답 시트(모델, 긴 응답), 채팅 설정 시트(기기 설정)와 실시간 이미지 안내의 조작입니다.
public enum ChatSettingsIntent: Sendable {
    /// 헤더의 모델 버튼입니다.
    case openResponse
    /// 입력 영역의 설정 버튼입니다.
    case openSettings
    /// 끌어내리기, 바깥 탭이나 닫기 버튼으로 시트를 닫았습니다. 안내도 함께 닫습니다.
    case close
    /// 모델 칸입니다. 화면은 누르는 즉시 시트를 닫고, 이미 고른 모델이면 저장하지 않습니다.
    case selectModel(code: String)
    case setLongResponse(Bool)
    case setRealtimeImage(Bool)
    case setChoices(Bool)
    case setBlockInput(Bool)
    /// 안내의 확인이나 덮개 탭입니다. 설정 시트는 그대로 둡니다.
    case closeImageGuide
}

public enum ChatSettingsEvent: Sendable {
    case modelsLoaded([ChatModel])
    case modelChanged(String?)
    case longResponseChanged(Bool)
    /// 서버가 저장을 확인했습니다. 다음 저장이 실패하면 이 값으로 되돌립니다.
    case modelSaved(String)
    case longResponseSaved(Bool)
    case sheetChanged(ChatSettingsSheet?)
    /// 안내를 엽니다. 설정 시트가 닫혀 있으면 함께 엽니다.
    case imageGuideChanged(Bool)
    case realtimeImageChanged(Bool)
    case choicesChanged(Bool)
    case inputModeChanged(ChatInputMode)
}

/// 채팅방 위의 설정 시트입니다. 한 번에 하나만 엽니다.
public enum ChatSettingsSheet: Equatable, Sendable {
    /// 채팅 응답 시트입니다. 모델과 긴 응답을 고릅니다.
    case response
    /// 채팅 설정 시트입니다. 실시간 이미지, AI 추천 입력과 블럭 입력을 켜고 끕니다.
    case settings
}

public struct ChatSettingsState: Equatable, Sendable {
    /// 이 채팅의 모델 코드입니다. 진입 때 상세에서 받고 그 뒤로는 사용자가 고른 값입니다.
    var model: String?
    /// 이 채팅의 긴 응답입니다. 값이 없으면 꺼짐입니다.
    public internal(set) var longResponse = false
    /// 서버에 저장됐다고 아는 값입니다. 저장에 실패하면 화면을 이 값으로 되돌립니다.
    var savedModel: String?
    var savedLongResponse = false
    public internal(set) var sheet: ChatSettingsSheet?
    /// 실시간 이미지 안내입니다. 열린 동안 설정 시트를 끌어내리거나 바깥을 눌러 닫지 못합니다.
    public internal(set) var isImageGuidePresented = false
}

extension ChatRoomStore {
    /// 기기 누적 정상 이어쓰기가 이 횟수가 되는 순간 한 번만 안내를 판정합니다.
    static let imageGuideTurnCount = 2

    /// 지금 설정으로 보낼 다음 턴의 비용입니다. 비용 버튼과 이프가 모자란지 미리 보는 데 씁니다.
    var nextTurnCost: ChatTurnCost {
        ChatTurnCost(
            model: state.selectedModel,
            policy: policies?.policy,
            trials: trials?.trials,
            realtimeImage: state.realtimeImageEnabled
        )
    }

    func handleSettings(_ intent: ChatSettingsIntent) async {
        await awaitDispatchedEvents()
        switch intent {
        case .openResponse:
            guard state.settings.sheet == nil, !state.menu.isPresented, state.selectedModel != nil else { return }
            dispatch(.settings(.sheetChanged(.response)))
        case .openSettings:
            guard state.settings.sheet == nil, !state.menu.isPresented else { return }
            dispatch(.settings(.sheetChanged(.settings)))
        case .close:
            dispatch(.settings(.sheetChanged(nil)))
        case .selectModel(let code):
            selectModel(code)
        case .setLongResponse(let enabled):
            setLongResponse(enabled)
        case .setRealtimeImage(let enabled):
            dispatch(.settings(.realtimeImageChanged(enabled)))
            preferences.setRealtimeImageEnabled(enabled)
        case .setChoices(let enabled):
            guard enabled != state.choicesEnabled else { return }
            analytics.track(.chatChoicesToggleClicked(chatId: chatId, enabled: enabled))
            dispatch(.settings(.choicesChanged(enabled)))
            preferences.setChoicesEnabled(enabled)
            if enabled { await generateChoicesIfNeeded() }
        case .setBlockInput(let enabled):
            let mode: ChatInputMode = enabled ? .block : .plain
            guard mode != state.composer.mode else { return }
            analytics.track(.chatInputModeSelected(chatId: chatId, mode: mode))
            dispatch(.settings(.inputModeChanged(mode)))
            preferences.setInputMode(mode)
        case .closeImageGuide:
            dispatch(.settings(.imageGuideChanged(false)))
        }
    }

    // MARK: 응답 설정

    /// 화면을 먼저 바꾸고 저장합니다. 저장 요청은 끊지 않아 서버에 닿았는지 모르는 값이 남지 않습니다.
    /// 실패했을 때 그사이 다른 모델을 고르지 않았으면 서버에 저장됐다고 아는 모델로 되돌립니다.
    private func selectModel(_ code: String) {
        guard code != state.settings.model, state.models.contains(where: { $0.code == code }) else { return }
        dispatch(.settings(.modelChanged(code)))
        saveSettings(.model(code: code))
    }

    /// 시트는 열린 채 둡니다. 실패하면 그사이 다시 바꾸지 않았을 때만 되돌립니다. 추가 비용은 없습니다.
    private func setLongResponse(_ enabled: Bool) {
        guard enabled != state.settings.longResponse else { return }
        dispatch(.settings(.longResponseChanged(enabled)))
        saveSettings(.longResponse(enabled))
    }

    private func saveSettings(_ change: ChatSettingsChange) {
        settingsSaveSerial += 1
        let (models, chatId) = (models, chatId)
        launch(Work.settingsSave(settingsSaveSerial)) { [weak self] _ throws(CancellationError) in
            let succeeded =
                if case .success = try await models.changeSettings(chatId: chatId, change) { true } else { false }
            await self?.settingsSaved(change, succeeded: succeeded)
        }
    }

    private func settingsSaved(_ change: ChatSettingsChange, succeeded: Bool) async {
        await awaitDispatchedEvents()
        let settings = state.settings
        switch change {
        case .model(let code):
            if succeeded {
                dispatch(.settings(.modelSaved(code)))
            } else if settings.model == code {
                dispatch(.settings(.modelChanged(settings.savedModel)))
                emit(.modelChangeFailed)
            }
        case .longResponse(let enabled):
            if succeeded {
                dispatch(.settings(.longResponseSaved(enabled)))
            } else if settings.longResponse == enabled {
                dispatch(.settings(.longResponseChanged(settings.savedLongResponse)))
                emit(.longResponseChangeFailed)
            }
        }
    }

    // MARK: 실시간 이미지 안내

    /// 생성 확인이 끝났습니다. 정상으로 끝난 이어쓰기면 기기 누적 횟수를 더하고, 2회 순간 이미지가 꺼져 있으면 안내를
    /// 기다립니다. 기다리는 안내는 다음 생성이 시작되면 미루고 그 생성이 끝난 뒤 다시 잽니다.
    func generationSettled(kind: ChatGenerationView.Kind) async {
        await awaitDispatchedEvents()
        if kind == .continue, state.lastGenerationConfirmed,
            preferences.recordCompletedTurn() == Self.imageGuideTurnCount, !state.realtimeImageEnabled
        {
            imageGuidePending = true
        }
        guard imageGuidePending else { return }
        let clock = clock
        launch(Work.imageGuide, policy: .restart) { [weak self] _ throws(CancellationError) in
            try await clock.sleep(for: .milliseconds(500))
            await self?.showImageGuide()
        }
    }

    /// 다른 시트나 알림창이 떠 있으면 겹쳐 열 수 없어 다음 생성 뒤로 미룹니다.
    private func showImageGuide() async {
        await awaitDispatchedEvents()
        // 이미 연 설정 시트에는 그 위에 안내만 덮습니다.
        guard imageGuidePending, state.content == .room, !state.isGenerating, !isRunning(Work.generation),
            state.settings.sheet != .response, !state.hasOtherPresentation
        else { return }
        imageGuidePending = false
        // 기다리는 사이 사용자가 직접 켰으면 안내할 것이 없습니다.
        guard !state.realtimeImageEnabled else { return }
        dispatch(.settings(.imageGuideChanged(true)))
    }

    nonisolated static func reduceSettings(_ state: inout ChatRoomState, _ event: ChatSettingsEvent) {
        switch event {
        case .modelsLoaded(let models):
            state.models = models
        case .modelChanged(let code):
            state.settings.model = code
        case .longResponseChanged(let enabled):
            state.settings.longResponse = enabled
        case .modelSaved(let code):
            state.settings.savedModel = code
        case .longResponseSaved(let enabled):
            state.settings.savedLongResponse = enabled
        case .sheetChanged(let sheet):
            state.settings.sheet = sheet
            if sheet != .settings { state.settings.isImageGuidePresented = false }
        case .imageGuideChanged(let presented):
            state.settings.isImageGuidePresented = presented
            if presented { state.settings.sheet = .settings }
        case .realtimeImageChanged(let enabled):
            state.realtimeImageEnabled = enabled
            // 강조한 스위치를 바꾸면 안내만 닫고 시트는 둡니다.
            state.settings.isImageGuidePresented = false
        case .choicesChanged(let enabled):
            state.choicesEnabled = enabled
        case .inputModeChanged(let mode):
            // 생성 중에도 바꿀 수 있습니다. 실패로 되살리는 입력은 그때의 모드를 따릅니다.
            state.composer.convert(to: mode)
            state.pendingBlockRemoval = nil
        }
    }
}

extension ChatRoomState {
    /// 설정 시트 말고 방 위에 시트, 알림창, 이미지 뷰어나 투어가 떠 있습니다. 다른 시트를 겹쳐 열지 않습니다.
    var hasOtherPresentation: Bool {
        shortage.isPresented || report.isPresented || menu.isPresented || menu.history != nil
            || menu.isDeleteConfirmPresented || menu.isDeleting || pendingTurnConfirmation != nil
            || pendingFill != nil || pendingBlockRemoval != nil || imageViewerURL != nil || tour != nil
    }
}

extension AnalyticsEvent {
    static func chatChoicesToggleClicked(chatId: String, enabled: Bool) -> AnalyticsEvent {
        AnalyticsEvent("client_chat_choicesToggle_clicked", ["chat_id": .string(chatId), "enabled": .bool(enabled)])
    }

    static func chatInputModeSelected(chatId: String, mode: ChatInputMode) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_chat_inputMode_selected",
            ["chat_id": .string(chatId), "mode": .string(mode == .block ? "block" : "plain")]
        )
    }
}
