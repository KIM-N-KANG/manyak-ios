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
            request: request,
            context: context
        )
    }

    func startGeneration(_ view: ChatGenerationView, request: ChatStreamRequest, context: ChatGenerationContext) {
        let streams = streams
        let settler = ChatSettler(chatId: chatId, details: details, clock: clock, analytics: analytics, trials: trials)
        let started = launch(Work.generation) { [weak self] output throws(CancellationError) in
            let end = try await streams.stream(chatId: settler.chatId, request) { event in
                await output.send(.generation(Self.event(for: event)))
            }
            // 결과를 확인하는 동안 Store를 붙들지 않아 방을 떠나면 작업과 함께 취소됩니다.
            let restored = try await settler.settle(end, context: context, output: output)
            await self?.settled(restoringFilled: restored ? context.filled : nil)
        }
        if started { dispatch(.generation(.started(view))) }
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
    func loaded() async {
        // 진입 직후 보낸 전송이 아직 반영되지 않았을 수 있어 생성 작업도 확인합니다.
        guard !isRunning(Work.generation) else { return }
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

/// 생성 결과를 확인합니다. Store를 붙들지 않도록 필요한 의존만 값으로 가집니다.
struct ChatSettler: Sendable {
    /// 확정용 상세를 다시 읽는 간격입니다. 즉시, 1초, 2초, 4초입니다.
    static let retryDelays: [Duration] = [.zero, .seconds(1), .seconds(2), .seconds(4)]

    let chatId: String
    let details: any ChatDetailSource
    let clock: any AppClock
    let analytics: any AnalyticsTracking
    let trials: (any TrialsAccess)?

    /// 끝난 방식에 따라 상세를 읽어 확정하거나 되돌립니다. 이프 부족 말고는 모두 상세로 확인합니다.
    /// - Returns: 보낸 입력을 되살렸는지입니다.
    func settle(
        _ end: ChatStreamEnd,
        context: ChatGenerationContext,
        output: MviOutput<ChatRoomEvent, ChatRoomEffect>
    ) async throws(CancellationError) -> Bool {
        if case .rejected(402, _) = end {
            await output.send(.generation(.cleared(nil, restoring: context.restoring)))
            await output.emit(.creditShortage)
            return true
        }
        guard let detail = try await loadDetailWithRetry() else {
            switch end {
            case .completed, .failed:
                await output.send(.generation(.roomFailed))
                return false
            case .rejected, .dropped, .unreachable:
                await output.send(.generation(.cleared(nil, restoring: context.restoring)))
                await showStreamFailure(context: context, output: output)
                return true
            }
        }
        switch end {
        case .completed:
            await confirm(detail, output: output)
            return false
        case .failed:
            await output.send(.generation(.cleared(detail, restoring: context.restoring)))
            await showStreamFailure(context: context, output: output)
            return true
        case .rejected(let status, _):
            await output.send(.generation(.cleared(detail, restoring: context.restoring)))
            // 409는 서버가 받지 않은 요청이라 안내 없이 최신 상태만 보입니다.
            if status != 409 { await showStreamFailure(context: context, output: output) }
            return true
        case .dropped, .unreachable:
            // 결과를 모르면 전송 시점보다 확정 턴이 늘었는지로 가립니다.
            if detail.turns.count > context.baseTurnCount {
                await confirm(detail, output: output)
                return false
            }
            await output.send(.generation(.cleared(detail, restoring: context.restoring)))
            await showStreamFailure(context: context, output: output)
            return true
        }
    }

    private func confirm(_ detail: ChatDetail, output: MviOutput<ChatRoomEvent, ChatRoomEffect>) async {
        await output.send(.generation(.confirmed(detail)))
        // 완료한 턴이 체험 한 회를 썼을 수 있어 비용 표시가 낡은 값을 보지 않게 다시 읽습니다.
        if let trials {
            Task { try? await trials.refresh() }
        }
    }

    private func showStreamFailure(
        context: ChatGenerationContext,
        output: MviOutput<ChatRoomEvent, ChatRoomEffect>
    ) async {
        guard !Task.isCancelled else { return }
        analytics.track(.chatStreamErrorShown(chatId: chatId, turnNumber: context.turnNumber))
        await output.emit(.streamFailed)
    }

    /// 상세를 즉시, 1초, 2초, 4초 뒤에 다시 읽습니다. 끝내 못 읽으면 `nil`입니다.
    func loadDetailWithRetry() async throws(CancellationError) -> ChatDetail? {
        for delay in Self.retryDelays {
            if delay > .zero { try await clock.sleep(for: delay) }
            if case .success(let detail) = try await details.chatDetail(id: chatId) { return detail }
        }
        return nil
    }
}
