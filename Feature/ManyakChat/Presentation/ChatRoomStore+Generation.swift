import Foundation
import ManyakAnalytics
import ManyakCommon

/// 채워 넣은 추천입니다. 위치는 서버 목록의 순번(0부터)입니다.
struct ChatFilledSuggestion: Equatable, Sendable {
    let text: String
    let position: Int
    let sourceTurnId: Int64?

    /// 보낸 문장이 채운 추천과 같은지입니다. 블럭으로 나눴다 이은 모양도 그대로 보낸 것으로 봅니다.
    func matches(_ userInput: String) -> Bool {
        let sent = userInput.trimmingCharacters(in: .whitespacesAndNewlines)
        return sent == text.trimmingCharacters(in: .whitespacesAndNewlines)
            || sent == ChatComposerDraft.normalized(text).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// 생성 하나를 시작할 때 고정한 값입니다. 결과를 판정할 때 이 값만 봅니다.
struct ChatGenerationContext: Sendable {
    /// 서버가 만들고 있던 생성을 이어받습니다. 보낸 입력이 화면에 없으므로 되살릴 입력이 없습니다.
    init(resuming generating: GeneratingTurn, in detail: ChatDetail) {
        let view = ChatGenerationView(resuming: generating, realtimeImage: false)
        kind = view.kind
        baseTurnCount = detail.turns.count
        restoring = nil
        filled = nil
        turnNumber = Self.turnNumber(of: view.kind, in: detail)
    }

    init(
        kind: ChatGenerationView.Kind,
        baseTurnCount: Int,
        restoring: ChatComposerDraft?,
        filled: ChatFilledSuggestion?,
        turnNumber: Int
    ) {
        self.kind = kind
        self.baseTurnCount = baseTurnCount
        self.restoring = restoring
        self.filled = filled
        self.turnNumber = turnNumber
    }

    /// 대신하는 턴이 목록에 있으면 그 순번, 아니면 새 턴 번호입니다.
    static func turnNumber(of kind: ChatGenerationView.Kind, in detail: ChatDetail) -> Int {
        switch kind {
        case .regenerate(let id), .edit(let id):
            (detail.turns.firstIndex { $0.id == id } ?? detail.turns.count) + 1
        case .continue:
            detail.turns.count + 1
        }
    }

    let kind: ChatGenerationView.Kind
    /// 전송 시점의 확정 턴 수입니다. 결과를 모를 때 새 턴이 저장됐는지 가립니다.
    let baseTurnCount: Int
    /// 실패하면 입력칸에 되살릴 보낸 입력입니다.
    let restoring: ChatComposerDraft?
    /// 보낼 때 채워 두었던 추천입니다. 입력을 되살리면 함께 되살립니다.
    let filled: ChatFilledSuggestion?
    /// 분석 이벤트의 턴 번호입니다.
    let turnNumber: Int
}

extension ChatRoomStore {
    // MARK: 전송

    func send() async {
        await awaitDispatchedEvents()
        guard state.detail != nil, !state.isGenerating, !isRunning(Work.generation) else { return }
        let composer = state.composer
        if composer.hasInput {
            let userInput = composer.userInput
            let source = source(of: userInput)
            startContinue(userInput: userInput, source: source, inputMode: composer.mode == .block ? "block" : "plain")
        } else if state.randomSendAvailability == true, let position = randomSuggestionPosition() {
            sendSuggestion(at: position)
        }
    }

    /// 채운 추천이 없으면 직접 쓴 입력이고, 있으면 그대로 보냈는지 고쳐 보냈는지로 나눕니다.
    private func source(of userInput: String) -> ChatInputSource {
        guard let filled else { return .typed }
        return filled.matches(userInput)
            ? .choice(sourceTurnId: filled.sourceTurnId, order: filled.position + 1)
            : .editedChoice(sourceTurnId: filled.sourceTurnId, order: filled.position + 1)
    }

    /// 공백이 아닌 추천 가운데 하나를 고릅니다. 서버가 기록하는 선택 위치가 어긋나지 않게 원래 목록의 순번을 돌려줍니다.
    private func randomSuggestionPosition() -> Int? {
        state.suggestions.items.indices.filter { !state.suggestions.items[$0].isBlank }.randomElement()
    }

    private func sendSuggestion(at position: Int) {
        let suggestions = state.suggestions
        guard suggestions.items.indices.contains(position) else { return }
        let text = suggestions.items[position].trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        // 바로 보낸 추천도 블럭으로 보낸 것과 같은 저장 본문이 되게 맞춥니다.
        let normalized = ChatComposerDraft.normalized(text)
        let userInput = normalized.isEmpty ? text : normalized
        analytics.track(.chatChoiceOptionSelected(chatId: chatId, turnNumber: nextTurnNumber, position: position))
        startContinue(
            userInput: userInput,
            source: .choice(sourceTurnId: suggestions.sourceTurnId, order: position + 1),
            inputMode: "choice"
        )
    }

    private var nextTurnNumber: Int {
        (state.detail?.turns.count ?? 0) + 1
    }

    private func startContinue(userInput: String, source: ChatInputSource, inputMode: String) {
        guard let detail = state.detail else { return }
        analytics.track(.chatMessageInputSubmitted(chatId: chatId, turnNumber: nextTurnNumber, inputMode: inputMode))
        let sentFilled = filled
        filled = nil
        cancel(Work.choices)
        let realtimeImage = state.realtimeImageEnabled
        let context = ChatGenerationContext(
            kind: .continue,
            baseTurnCount: detail.turns.count,
            restoring: state.composer,
            filled: sentFilled,
            turnNumber: nextTurnNumber
        )
        let request = ChatStreamRequest.continue(
            userInput: userInput,
            source: source,
            lastTurnId: detail.turns.last?.id,
            realtimeImage: realtimeImage
        )
        startGeneration(
            ChatGenerationView(kind: .continue, userInput: userInput, realtimeImage: realtimeImage),
            first: request,
            context: context
        )
    }

    /// 생성을 따라가고 결과를 확인합니다. 확인 단계가 아직 따라가지 않은 생성을 찾으면 같은 작업에서 새 라운드로 이어받습니다.
    /// - Parameters:
    ///   - first: 첫 연결 요청입니다. 진입 때 이어받기면 `nil`입니다.
    ///   - knownGenerationId: 이미 아는 생성 ID입니다.
    func startGeneration(
        _ view: ChatGenerationView,
        first: ChatStreamRequest?,
        knownGenerationId: String? = nil,
        context: ChatGenerationContext
    ) {
        let follower = ChatGenerationFollower(chatId: chatId, streams: streams, details: details, clock: clock)
        let settler = ChatSettler(chatId: chatId, details: details, clock: clock, analytics: analytics, trials: trials)
        let realtimeImage = state.realtimeImageEnabled
        let started = launch(Work.generation) { [weak self] output throws(CancellationError) in
            var round = (first: first, knownId: knownGenerationId, context: context)
            var restoredFilled: ChatFilledSuggestion?
            while true {
                let (result, followedId) = try await follower.follow(
                    first: round.first,
                    knownGenerationId: round.knownId
                ) { event in
                    await output.send(.generation(Self.event(for: event)))
                }
                // 결과를 확인하는 동안 Store를 붙들지 않아 방을 떠나면 작업과 함께 취소됩니다.
                let outcome = try await settler.settle(
                    result,
                    followedGenerationId: followedId,
                    context: round.context,
                    output: output
                )
                if outcome.restored, restoredFilled == nil { restoredFilled = round.context.filled }
                guard let next = outcome.next else { break }
                let view = ChatGenerationView(resuming: next.generating, realtimeImage: realtimeImage)
                await output.send(.generation(.started(view)))
                round = (
                    nil, next.generating.generationId, ChatGenerationContext(resuming: next.generating, in: next.detail)
                )
            }
            await self?.settled(restoringFilled: restoredFilled)
        }
        if started { dispatch(.generation(.started(view, clearsComposer: first != nil && view.kind == .continue))) }
    }

    private nonisolated static func event(for event: ChatStreamEvent) -> ChatGenerationEvent {
        switch event {
        case .started: .restarted
        case .token(let text): .tokenAppended(text)
        case .characterImage(let name, let url): .imageAppended(name: name, url: url)
        }
    }

    /// 결과 확인이 끝났습니다. 보낸 입력을 되살렸으면 채웠던 추천도 되살려 다시 보낼 때 출처가 유지되게 합니다.
    private func settled(restoringFilled filled: ChatFilledSuggestion?) async {
        if let filled, self.filled == nil { self.filled = filled }
        await generateChoicesIfNeeded()
    }

    // MARK: 추천

    /// 진입과 확정 뒤 추천이 켜져 있고 마지막 턴에 추천이 없으면 만듭니다. 생성 중에는 만들지 않습니다.
    /// 진입한 방에 서버가 만들고 있는 생성이 있으면 들어오자마자 진행 블록을 열고 이어받습니다. 새 생성과 과금은 없습니다.
    func loaded() async {
        // 진입 직후 보낸 전송이 아직 반영되지 않았을 수 있어 생성 작업도 확인합니다.
        guard !isRunning(Work.generation) else { return }
        await awaitDispatchedEvents()
        if let detail = state.detail, let generating = detail.generatingTurn {
            startGeneration(
                ChatGenerationView(resuming: generating, realtimeImage: state.realtimeImageEnabled),
                first: nil,
                knownGenerationId: generating.generationId,
                context: ChatGenerationContext(resuming: generating, in: detail)
            )
            return
        }
        await generateChoicesIfNeeded()
    }

    func generateChoicesIfNeeded() async {
        await awaitDispatchedEvents()
        guard state.choicesEnabled, !state.isGenerating, let last = state.detail?.turns.last, last.choices.isEmpty
        else { return }
        let (choices, details, chatId) = (choices, details, chatId)
        let turnId = last.id
        cancel(Work.choices)
        launch(Work.choices) { output throws(CancellationError) in
            await output.send(.choicesProgressChanged(.loading(turnId: turnId)))
            guard case .success = try await choices.generateChoices(chatId: chatId, turnId: turnId),
                case .success(let detail) = try await details.chatDetail(id: chatId)
            else {
                await output.send(.choicesProgressChanged(.failed(turnId: turnId)))
                return
            }
            await output.send(.choicesLoaded(detail))
        }
    }

    func handleSuggestion(_ intent: ChatSuggestionIntent) async {
        await awaitDispatchedEvents()
        guard !state.isGenerating else { return }
        switch intent {
        case .send(let position):
            guard !isRunning(Work.generation), state.detail != nil else { return }
            sendSuggestion(at: position)
        case .fill(let position):
            guard state.suggestions.items.indices.contains(position) else { return }
            analytics.track(
                .chatChoiceFillButtonClicked(chatId: chatId, turnNumber: nextTurnNumber, position: position)
            )
            // 쓰던 입력이 있으면 바꿀지 먼저 묻습니다.
            if state.composer.hasInput {
                dispatch(.fillConfirmationChanged(position: position))
            } else {
                fill(at: position)
            }
        case .confirmFill(let position):
            fill(at: position)
        case .cancelFill:
            dispatch(.fillConfirmationChanged(position: nil))
        case .retry:
            guard case .failed = state.visibleChoicesProgress else { return }
            await generateChoicesIfNeeded()
        }
    }

    private func fill(at position: Int) {
        let suggestions = state.suggestions
        guard suggestions.items.indices.contains(position) else { return }
        let text = suggestions.items[position]
        analytics.track(.chatChoiceFillButtonClicked(chatId: chatId, turnNumber: nextTurnNumber, position: position))
        filled = ChatFilledSuggestion(text: text, position: position, sourceTurnId: suggestions.sourceTurnId)
        dispatch(.suggestionFilled(text))
    }
}
