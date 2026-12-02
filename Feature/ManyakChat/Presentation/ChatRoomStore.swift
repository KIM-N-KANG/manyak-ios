import Foundation
import ManyakAnalytics
import ManyakCommon
import ManyakDesignSystem
import ManyakReport
import Observation

public enum ChatRoomIntent: Sendable {
    /// 화면이 처음 보였습니다. 위에 쌓인 화면에서 돌아올 때는 다시 읽지 않습니다.
    case appeared
    /// 방 오류 상태의 다시 시도입니다.
    case retry
    /// 채팅 응답(모델, 긴 응답)과 채팅 설정 시트, 실시간 이미지 안내입니다.
    case settings(ChatSettingsIntent)
    /// 헤더 더보기 메뉴의 항목과 그 항목이 연 화면입니다.
    case menu(ChatMenuIntent)
    case shortage(CreditShortageIntent)
    case report(StoryReportIntent)
    /// 외부 진입이 방 위의 시트와 알림창을 걷습니다.
    case dismissForExternalEntry
    /// 본문의 인물이나 장면 이미지입니다. 허용 주소를 통과하고 지금 상세에 있는 그림만 엽니다.
    case openImage(URL, isCharacter: Bool)
    case closeImageViewer
    case composer(ChatComposerIntent)
    /// 전송 버튼입니다. 입력이 비었으면 보이는 추천 가운데 하나를 무작위로 보냅니다.
    case send
    case suggestion(ChatSuggestionIntent)
    case turn(ChatTurnIntent)
    /// 앱이 백그라운드로 갔습니다. 진행 중인 생성 작업을 끊고 복귀에 쓸 값을 남깁니다.
    case enteredBackground
    /// 앱이 백그라운드를 벗어났습니다. 끊은 생성이 있으면 남긴 값으로 다시 확인합니다.
    case leftBackground
    #if DEBUG
        /// 서버에 보내지 않고 진행 블록을 그립니다. 화면을 누를 도구 없이 대기 모양을 캡처할 때만 씁니다.
        case debugPreviewGeneration(ChatGenerationView)
    #endif
}

/// 추천 입력의 조작입니다. 위치는 서버가 준 목록의 순번(0부터)입니다.
public enum ChatSuggestionIntent: Sendable {
    /// 추천 본문을 눌러 바로 보냅니다.
    case send(position: Int)
    /// 연필 버튼입니다. 입력에 채워 고쳐 보낼 수 있게 합니다. 쓰던 입력이 있으면 바꿀지 묻습니다.
    case fill(position: Int)
    /// 바꾸기 확인입니다. 확인창이 닫히며 보내는 취소와 순서가 바뀌어도 되도록 대상을 싣습니다.
    case confirmFill(position: Int)
    case cancelFill
    /// 추천을 만들지 못한 자리의 다시 시도입니다.
    case retry
}

public enum ChatRoomEvent: Sendable {
    case loadStarted
    case loaded(ChatDetail)
    case loadFailed
    case settings(ChatSettingsEvent)
    case imageViewerChanged(URL?)
    case composer(ChatComposerEvent)
    case generation(ChatGenerationEvent)
    case choicesProgressChanged(ChatChoicesProgress?)
    /// 추천을 만든 뒤 다시 읽은 상세입니다. 생성 중이면 반영하지 않습니다.
    case choicesLoaded(ChatDetail)
    case suggestionFilled(String)
    case fillConfirmationChanged(position: Int?)
    case turnConfirmationChanged(ChatTurnConfirmation?)
    case menu(ChatMenuEvent)
    case shortage(CreditShortageEvent)
    case report(StoryReportEvent)
}

public enum ChatGenerationEvent: Sendable {
    /// 진행 블록을 엽니다. 이어쓰기면 보낸 입력을 비웁니다.
    case started(ChatGenerationView, ChatGenerationProgress, clearsComposer: Bool = false)
    /// 스트림이 처음부터 다시 왔습니다. 받은 조각을 비우고 다시 쌓습니다. 생성 ID를 받았으면 복귀에 쓰려고 남깁니다.
    case restarted(generationId: String?)
    /// 따라가기가 끝나 결과를 확인합니다. 확인하다 끊기면 복귀 때 같은 결과로 다시 확인합니다.
    case settling(ChatSettlingResult)
    /// 백그라운드로 작업을 끊었습니다. 진행 블록과 입력 잠금은 그대로 둡니다.
    case paused
    /// 끊었던 생성을 다시 확인하기 시작했습니다.
    case resumed
    case tokenAppended(String)
    case imageAppended(name: String, url: String)
    /// 확정 턴으로 한 번에 바꿉니다. 진행 조각은 상세를 받은 이 순간에만 지웁니다.
    case confirmed(ChatDetail)
    /// 진행 블록을 걷고 받은 상세가 있으면 보입니다. 되살릴 입력이 있으면 그사이 새로 쓴 입력이 없을 때만 되돌립니다.
    case cleared(ChatDetail?, restoring: ChatComposerDraft?)
    /// 확정용 상세를 끝내 읽지 못했습니다. 방 오류 상태와 다시 시도를 보입니다.
    case roomFailed
}

public enum ChatRoomEffect: Equatable, Sendable {
    /// 생성 중이라 입력을 받지 않는다고 짧게 알립니다. 반복해 누르면 직전 안내를 바꿉니다.
    case inputLocked
    /// 응답 생성에 실패했다고 알립니다.
    case streamFailed
    /// 이프 충전 화면을 같은 탭 스택에 쌓습니다. 채팅방은 그 아래에 남습니다.
    case openCreditCharge
    /// 새 채팅으로 지금 방을 바꿉니다.
    case openChat(chatId: String)
    case newChatFailed
    /// 시스템 공유 시트를 엽니다.
    case share(ChatShareMessage)
    case shareFailed
    /// 방을 지웠습니다. 방을 걷고 채팅 탭 루트로 갑니다.
    case deleted
    case deleteFailed
    case historyRefreshFailed
    case attendance(AttendanceOutcome)
    /// 고른 모델을 저장하지 못해 이전 모델로 되돌렸습니다.
    case modelChangeFailed
    case longResponseChangeFailed
}

public struct ChatRoomState: Equatable, Sendable {
    /// 서버가 확정한 상세입니다. 진행 중 응답은 여기에 섞지 않습니다.
    public internal(set) var detail: ChatDetail?
    var loadFailed = false
    /// 열린 이미지 뷰어의 주소입니다. 라우트와 저장 상태에 넣지 않아 프로세스가 끝나면 다시 열리지 않습니다.
    var imageViewerURL: URL?
    /// 작성 중인 입력입니다. 방을 떠나면 사라집니다.
    public internal(set) var composer: ChatComposerDraft
    /// 진행 중이거나 결과를 확인 중인 생성의 표시입니다.
    public internal(set) var generation: ChatGenerationView?
    /// 진행 중인 생성을 다시 확인할 때 쓰는 값입니다. `generation`과 함께 생기고 함께 사라집니다.
    var generationProgress: ChatGenerationProgress?
    /// 삭제를 확인 중인 칸입니다.
    var pendingBlockRemoval: Int?
    /// 기기 설정의 AI 추천 입력입니다.
    var choicesEnabled: Bool
    /// 기기 설정의 실시간 이미지입니다. 요청을 시작할 때 이 값을 진행 블록과 요청에 함께 고정합니다.
    var realtimeImageEnabled: Bool
    /// 마지막 턴의 추천을 만드는 중이거나 만들지 못했습니다. 대상 턴이 마지막 턴일 때만 보입니다.
    var choicesProgress: ChatChoicesProgress?
    /// 바꿀지 확인 중인 추천의 위치입니다.
    var pendingFill: Int?
    /// 확인 창을 띄운 턴 조작입니다.
    var pendingTurnConfirmation: ChatTurnConfirmation?
    /// 시작한 생성의 수입니다. 앞 생성이 끝나자마자 같은 자리에서 다음 생성을 이어받아도 새 생성으로 알아봅니다.
    var generationSerial = 0
    /// 마지막으로 끝난 생성이 응답을 확정했습니다. 실패, 거절과 크레딧 부족이면 거짓입니다.
    var lastGenerationConfirmed = false
    /// 사용자가 보낸 입력의 수입니다. 보낼 때마다 햅틱을 한 번 줍니다.
    var sentCount = 0
    /// 고를 수 있는 모델입니다. 받지 못했으면 비어 있고 헤더에 모델 버튼을 두지 않습니다.
    var models: [ChatModel] = []
    /// 채팅별 응답 설정과 채팅 설정 시트, 실시간 이미지 안내입니다.
    public internal(set) var settings = ChatSettingsState()
    public internal(set) var menu = ChatMenuState()
    /// 이프 부족 시트입니다. 화면 테마와 글자 크기가 바뀌어도 유지합니다.
    public internal(set) var shortage = CreditShortageState()
    public internal(set) var report = StoryReportState()

    init(inputMode: ChatInputMode = .block, choicesEnabled: Bool = true, realtimeImageEnabled: Bool = false) {
        composer = ChatComposerDraft(mode: inputMode)
        self.choicesEnabled = choicesEnabled
        self.realtimeImageEnabled = realtimeImageEnabled
    }

    /// 생성과 이어받기 중입니다. 입력, 전송과 턴 조작을 잠그고 설정은 그대로 둡니다.
    public var isGenerating: Bool {
        generation != nil
    }

    /// 지금 보일 추천입니다. 턴이 없으면 처음 추천을 설정과 관계없이 쓰고, 턴이 있으면 추천이 켜져 있을 때 마지막 턴의 추천입니다.
    var suggestions: ChatSuggestions {
        guard let detail else { return ChatSuggestions(items: [], sourceTurnId: nil) }
        guard let last = detail.turns.last else {
            return ChatSuggestions(items: detail.suggestedInputs, sourceTurnId: nil)
        }
        return ChatSuggestions(items: choicesEnabled ? last.choices : [], sourceTurnId: last.id)
    }

    /// 마지막 턴의 추천 진행 상태입니다. 추천이 꺼져 있거나 대상이 마지막 턴이 아니면 보이지 않습니다.
    var visibleChoicesProgress: ChatChoicesProgress? {
        guard choicesEnabled, let progress = choicesProgress, progress.turnId == detail?.turns.last?.id else {
            return nil
        }
        return progress
    }

    /// 입력이 비었을 때 무작위로 보낼 추천이 있는지입니다. 추천이 꺼져 있으면 `nil`이라 전송 버튼은 무작위 전송이 아닙니다.
    var randomSendAvailability: Bool? {
        choicesEnabled ? suggestions.hasCandidate : nil
    }

    var content: ChatRoomContent {
        if detail != nil { return .room }
        return loadFailed ? .failed : .loading
    }

    /// 헤더 제목입니다. 스토리가 지워졌거나 제목이 비면 "삭제된 스토리"로 대신합니다.
    var title: String? {
        guard let detail else { return nil }
        return detail.storyTitle ?? ChatText.deletedStory
    }

    /// 다시 생성 버튼을 둘 턴입니다. 마지막 턴에 응답이 있고 엔딩에 닿지 않았을 때만 있습니다.
    /// 엔딩에 닿은 턴은 서버가 재생성을 거절하므로 누를 수 있는 실패가 되지 않게 버튼을 두지 않습니다.
    var regenerableTurnId: Int64? {
        guard let last = detail?.turns.last, !last.aiOutput.isBlank, last.reachedEnding == nil else { return nil }
        return last.id
    }

    /// 이 채팅에 적용한 모델입니다. 목록에 없는 코드면 고를 것이 없어 없습니다.
    var selectedModel: ChatModel? {
        guard let code = settings.model else { return nil }
        return models.first { $0.code == code }
    }

    /// 대화 영역에 그릴 항목입니다. AI 생성 안내, 프롤로그, 턴 순서입니다.
    var transcript: [ChatTranscriptItem] {
        guard let detail else { return [] }
        var items: [ChatTranscriptItem] = [.aiNotice]
        if !detail.prologue.isBlank { items.append(.prologue(detail.prologue)) }
        var placed = false
        for turn in detail.turns {
            switch generation?.kind {
            case .regenerate(let id) where id == turn.id:
                // 재생성은 사용자 입력을 두고 그 턴의 응답 자리에 진행 블록을 둡니다.
                if let generation { items.append(.regenerating(turn, generation)) }
                placed = true
            case .edit(let id) where id == turn.id:
                // 입력 수정은 고친 턴 자리에 진행 블록을 두고 그 뒤 턴은 화면에서만 숨깁니다.
                if let generation { items.append(.generation(generation)) }
                return items
            default:
                items.append(.turn(turn))
            }
        }
        if let generation {
            // 대상 턴을 목록에서 찾지 못한 재생성과 입력 수정도 진행 블록이 보이도록 끝에 둡니다.
            if !placed { items.append(.generation(generation)) }
        } else if suggestions.hasCandidate || visibleChoicesProgress != nil {
            items.append(.suggestions(suggestions, progress: visibleChoicesProgress))
        }
        return items
    }
}

/// 채팅방의 Store입니다. 확정 상세를 메모리에 둡니다.
///
/// 진입마다 새 Store가 상세를 새로 읽습니다. 프로세스가 끝나면 방을 다시 열지 않으므로 저장하지 않습니다.
@MainActor
public final class ChatRoomStore: MviStore<ChatRoomIntent, ChatRoomEvent, ChatRoomState, ChatRoomEffect> {
    enum Work: Hashable {
        case load
        case models
        case generation
        case choices
        case newChat
        case share
        case delete
        case credit
        /// 응답 설정 저장입니다. 앞 저장을 끊지 않도록 요청마다 따로 둡니다.
        case settingsSave(Int)
        case imageGuide
    }

    public let chatId: String
    let details: any ChatDetailSource
    let models: any ChatModelSource
    let streams: any ChatGenerationStreaming
    let choices: any ChatChoicesGenerating
    let preferences: any ChatDevicePreferences
    let trials: (any TrialsAccess)?
    /// 아는 잔액과 오늘 출석 여부입니다. 메뉴 머리글과 이프 부족 시트가 씁니다.
    let credits: any MemberCreditAccess
    let policies: (any CreditPolicyAccess)?
    let menuServices: ChatRoomMenuServices
    let shortageController: CreditShortageController<ChatRoomEvent, ChatRoomEffect>
    let historyController: CreditHistoryController
    let report: StoryReportController
    let analytics: any AnalyticsTracking
    let clock: any AppClock
    private var hasAppeared = false
    /// 앱이 백그라운드에 있습니다. 그동안 시작한 이어받기는 곧바로 끊습니다.
    var isInBackground = false
    /// 백그라운드가 생성 작업을 끊었습니다. 확인을 마친 뒤의 뒤처리를 복귀 때 이어서 합니다.
    var interruptedGeneration = false
    /// 채워 넣은 추천입니다. 보낼 때 추천을 그대로 보냈는지 고쳐 보냈는지 가립니다.
    var filled: ChatFilledSuggestion?
    /// 실시간 이미지 안내를 기다립니다. 저장하지 않아 방을 떠나면 사라집니다.
    var imageGuidePending = false
    var settingsSaveSerial = 0

    /// - Parameters:
    ///   - trials: 턴을 마친 뒤 체험 사용량을 다시 읽습니다. 비용 계산에도 씁니다.
    ///   - credits: 아는 잔액입니다. 잔액, 정책이나 체험을 모르면 미리 막지 않고 서버 판단에 맡깁니다.
    public init(
        chatId: String,
        details: any ChatDetailSource,
        models: any ChatModelSource,
        streams: any ChatGenerationStreaming,
        choices: any ChatChoicesGenerating,
        preferences: any ChatDevicePreferences,
        trials: (any TrialsAccess)?,
        credits: any MemberCreditAccess,
        policies: (any CreditPolicyAccess)? = nil,
        menu: ChatRoomMenuServices,
        analytics: any AnalyticsTracking,
        clock: any AppClock
    ) {
        self.chatId = chatId
        self.details = details
        self.models = models
        self.streams = streams
        self.choices = choices
        self.preferences = preferences
        self.trials = trials
        self.credits = credits
        self.policies = policies
        menuServices = menu
        shortageController = CreditShortageController(
            attendance: menu.attendance,
            members: credits,
            event: { .shortage($0) },
            effect: { .attendance($0) }
        )
        historyController = CreditHistoryController(reader: menu.transactions)
        report = StoryReportController(source: .chat, submitter: menu.reports, analytics: analytics)
        self.analytics = analytics
        self.clock = clock
        // 기기 설정은 진입할 때 한 번 읽고 그 뒤로는 화면 상태가 기준입니다.
        super.init(
            initialState: ChatRoomState(
                inputMode: preferences.inputMode,
                choicesEnabled: preferences.choicesEnabled,
                realtimeImageEnabled: preferences.realtimeImageEnabled
            )
        )
    }

    public override func handle(_ intent: ChatRoomIntent) async {
        switch intent {
        case .appeared:
            guard !hasAppeared else { return }
            hasAppeared = true
            analytics.track(.chatViewed(chatId: chatId))
            load()
        case .retry:
            await awaitDispatchedEvents()
            guard state.content == .failed, !isRunning(Work.load) else { return }
            analytics.track(.chatRetryButtonClicked(chatId: chatId))
            load()
        case .settings(let intent):
            await handleSettings(intent)
        case .menu, .shortage, .report, .dismissForExternalEntry:
            await handleOverlays(intent)
        case .openImage(let url, let isCharacter):
            await openImage(url, isCharacter: isCharacter)
        case .closeImageViewer:
            dispatch(.imageViewerChanged(nil))
        case .composer(let intent):
            await handleComposer(intent)
        case .send:
            await send()
        case .suggestion(let intent):
            await handleSuggestion(intent)
        case .turn(let intent):
            await handleTurn(intent)
        case .enteredBackground:
            pauseGeneration()
        case .leftBackground:
            await resumeGeneration()
        #if DEBUG
            case .debugPreviewGeneration(let view):
                debugPreview(view)
        #endif
        }
    }

    #if DEBUG
        private func debugPreview(_ view: ChatGenerationView) {
            var empty = view
            empty.pieces = []
            let context = ChatGenerationContext(
                kind: view.kind,
                baseTurnCount: 0,
                restoring: nil,
                filled: nil,
                turnNumber: 1
            )
            dispatch(
                .generation(
                    .started(
                        empty,
                        ChatGenerationProgress(context: context),
                        clearsComposer: view.kind == .continue
                    )
                )
            )
            for piece in view.pieces {
                switch piece {
                case .text(let text): dispatch(.generation(.tokenAppended(text)))
                case .image(let name, let url): dispatch(.generation(.imageAppended(name: name, url: url)))
                }
            }
        }
    #endif

    private func handleComposer(_ intent: ChatComposerIntent) async {
        switch intent {
        case .editBlock(let id, let text):
            dispatch(.composer(.blockEdited(id: id, text: text)))
        case .editPlain(let text):
            dispatch(.composer(.plainEdited(text)))
        case .addBlock(let kind):
            await awaitDispatchedEvents()
            guard !state.isGenerating, state.composer.mode == .block, state.composer.canAddBlock else { return }
            analytics.track(.chatAddBlockButtonClicked(chatId: chatId, kind: kind))
            dispatch(.composer(.blockAdded(kind)))
        case .situationInserted:
            await awaitDispatchedEvents()
            guard !state.isGenerating else { return }
            analytics.track(.chatSituationInsertButtonClicked(chatId: chatId))
        case .removeBlock(let id):
            await awaitDispatchedEvents()
            guard !state.isGenerating, let block = state.composer.blocks.first(where: { $0.id == id }) else { return }
            if block.text.isBlank {
                removeBlock(block)
            } else {
                dispatch(.composer(.blockRemovalRequested(id: id)))
            }
        case .confirmBlockRemoval(let id):
            await awaitDispatchedEvents()
            dispatch(.composer(.blockRemovalRequested(id: nil)))
            if let block = state.composer.blocks.first(where: { $0.id == id }), !state.isGenerating {
                removeBlock(block)
            }
        case .cancelBlockRemoval:
            dispatch(.composer(.blockRemovalRequested(id: nil)))
        case .lockedInputTapped:
            emit(.inputLocked)
        }
    }

    private func openImage(_ url: URL, isCharacter: Bool) async {
        await awaitDispatchedEvents()
        guard ManyakImageURL.characterImage(url.absoluteString) != nil, state.showsImage(url) else { return }
        // 인물 이미지만 셉니다. 장면 이미지는 뷰어만 엽니다.
        if isCharacter { analytics.track(.chatCharacterImageClicked(chatId: chatId)) }
        dispatch(.imageViewerChanged(url))
    }

    private func removeBlock(_ block: ChatInputBlock) {
        analytics.track(.chatRemoveBlockButtonClicked(chatId: chatId, kind: block.kind))
        dispatch(.composer(.blockRemoved(id: block.id)))
    }

    private func load() {
        let details = details
        let analytics = analytics
        let chatId = chatId
        // 상세와 함께 받아 헤더의 모델 버튼이 방이 열린 뒤 늦게 끼어들지 않게 합니다.
        loadModelsIfNeeded()
        refreshCredit()
        let started = launch(Work.load) { [weak self] output throws(CancellationError) in
            switch try await details.chatDetail(id: chatId) {
            case .success(let detail):
                await output.send(.loaded(detail))
                await self?.loaded()
            case .failure:
                analytics.track(.chatLoadErrorShown(chatId: chatId))
                await output.send(.loadFailed)
            }
        }
        if started { dispatch(.loadStarted) }
    }

    /// 메뉴 머리글의 잔액과 생성 전 선검사가 서버와 어긋나지 않게 방에 들어올 때 다시 읽습니다. 실패하면 받아 둔 값을 씁니다.
    private func refreshCredit() {
        let credits = credits
        launch(Work.credit) { _ throws(CancellationError) in
            _ = try await credits.refreshMemberCredit()
        }
    }

    /// 모델 이름은 헤더에만 쓰여 받지 못해도 방은 그대로 열고 다음 진입에서 다시 받습니다.
    private func loadModelsIfNeeded() {
        guard state.models.isEmpty else { return }
        let models = models
        launch(Work.models) { output throws(CancellationError) in
            if case .success(let list) = try await models.chatModels() {
                await output.send(.settings(.modelsLoaded(list)))
            }
        }
    }

    public override nonisolated static func reduce(_ state: ChatRoomState, _ event: ChatRoomEvent) -> ChatRoomState {
        var reduced = reduced(state, event)
        reduced.closeViewerIfImageGone(since: state)
        return reduced
    }

    private nonisolated static func reduced(_ state: ChatRoomState, _ event: ChatRoomEvent) -> ChatRoomState {
        var state = state
        switch event {
        case .loadStarted:
            state.loadFailed = false
        case .loaded(let detail):
            state.loadFailed = false
            state.detail = detail
            // 응답 설정은 진입 때 상세에서 한 번 받고 그 뒤로는 사용자가 고른 값이 기준입니다.
            state.settings.model = detail.model
            state.settings.longResponse = detail.longResponse
            state.settings.savedModel = detail.model
            state.settings.savedLongResponse = detail.longResponse
        case .loadFailed:
            state.loadFailed = true
        case .settings(let event):
            reduceSettings(&state, event)
        case .imageViewerChanged(let url):
            state.imageViewerURL = url
        case .composer(let event):
            // 생성 중에는 화면이 입력을 잠그지만 잠금 전에 출발한 입력도 여기서 버립니다.
            guard !state.isGenerating else { return state }
            reduceComposer(&state, event)
        case .generation(let event):
            reduceGeneration(&state, event)
        case .choicesProgressChanged, .choicesLoaded, .suggestionFilled, .fillConfirmationChanged:
            reduceSuggestions(&state, event)
        case .turnConfirmationChanged(let confirmation):
            state.pendingTurnConfirmation = confirmation
        case .menu(let event):
            state.menu = ChatMenuState.reduced(state.menu, event)
        case .shortage(let event):
            state.shortage = state.shortage.reduced(event)
        case .report(let event):
            state.report = state.report.reduced(event)
        }
        return state
    }

    private nonisolated static func reduceGeneration(_ state: inout ChatRoomState, _ event: ChatGenerationEvent) {
        switch event {
        case .started(let view, let progress, let clearsComposer):
            state.generation = view
            state.generationProgress = progress
            state.generationSerial += 1
            state.choicesProgress = nil
            state.pendingFill = nil
            state.pendingBlockRemoval = nil
            state.pendingTurnConfirmation = nil
            // 보낸 입력만 비웁니다. 이어받는 생성은 되살린 입력을 지우지 않습니다.
            if clearsComposer {
                state.composer.clear()
                state.sentCount += 1
            }
        case .restarted(let generationId):
            state.generation?.pieces = []
            if let generationId { state.generationProgress?.generationId = generationId }
        case .settling(let result):
            state.generationProgress?.settling = result
        case .paused:
            state.generationProgress?.isPaused = true
        case .resumed:
            state.generationProgress?.isPaused = false
        case .tokenAppended(let token):
            state.generation?.append(token: token)
        case .imageAppended(let name, let url):
            // 허용하지 않은 주소와 이름 없는 이미지는 요청하지 않고 버립니다.
            guard !name.isBlank, ManyakImageURL.characterImage(url) != nil else { return }
            state.generation?.pieces.append(.image(name: name, url: url))
        case .confirmed(let detail):
            state.detail = detail
            state.lastGenerationConfirmed = true
            state.generation = nil
            state.generationProgress = nil
        case .cleared(let detail, let restoring):
            state.lastGenerationConfirmed = false
            state.generation = nil
            state.generationProgress = nil
            if let detail { state.detail = detail }
            if let restoring, !state.composer.hasInput { state.composer.restore(restoring) }
        case .roomFailed:
            state.lastGenerationConfirmed = false
            state.generation = nil
            state.generationProgress = nil
            state.detail = nil
            state.loadFailed = true
        }
    }

    private nonisolated static func reduceComposer(_ state: inout ChatRoomState, _ event: ChatComposerEvent) {
        switch event {
        case .blockEdited(let id, let text): state.composer.updateBlock(id: id, text: text)
        case .plainEdited(let text): state.composer.updatePlain(text)
        case .blockAdded(let kind): state.composer.addBlock(kind)
        case .blockRemoved(let id): state.composer.removeBlock(id: id)
        case .blockRemovalRequested(let id): state.pendingBlockRemoval = id
        }
    }
}
