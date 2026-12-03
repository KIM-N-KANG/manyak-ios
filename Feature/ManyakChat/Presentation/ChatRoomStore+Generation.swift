import Foundation
import ManyakAnalytics
import ManyakCommon
import ManyakDesignSystem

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
struct ChatGenerationContext: Equatable, Sendable {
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

/// 생성 작업이 시작할 자리입니다.
enum ChatGenerationStep: Sendable {
    /// 첫 연결 요청이나 아는 생성 ID에서 따라가기부터 합니다.
    case follow(first: ChatStreamRequest?, knownGenerationId: String?)
    /// 따라가기가 끝난 결과를 확인합니다.
    case settle(ChatSettlingResult)
}

/// 진행 중인 생성을 다시 확인할 때 쓰는 값입니다. 백그라운드에서 작업을 끊어도 메모리에 남아 복귀를 이 값에서 시작합니다.
public struct ChatGenerationProgress: Equatable, Sendable {
    let context: ChatGenerationContext
    /// 마지막으로 받은 생성 ID입니다. 복귀 때 이 ID로 먼저 다시 붙습니다.
    var generationId: String?
    /// 확인 중이던 결과입니다. 있으면 복귀 때 다시 따라가지 않고 같은 결과로 확인합니다.
    var settling: ChatSettlingResult?
    /// 백그라운드로 작업을 끊었습니다.
    var isPaused = false

    init(context: ChatGenerationContext, generationId: String? = nil) {
        self.context = context
        self.generationId = generationId
    }
}

/// 따라가기가 끝난 결과와 그 라운드에서 따라간 생성 ID입니다.
public struct ChatSettlingResult: Equatable, Sendable {
    let result: ChatFollowResult
    let followedGenerationId: String?
}

extension ChatRoomStore {
    // MARK: 백그라운드

    /// 시작, 수신, 이어받기와 확인을 모두 끊습니다. 진행 블록과 입력 잠금은 남겨 복귀 판정이 끝날 때까지 다시 보내지 못하게 합니다.
    /// 취소한 작업이 늦게 보내는 Event는 Store에 닿지 않으므로 남은 값은 화면이 본 마지막 상태와 같습니다.
    func pauseGeneration() {
        isInBackground = true
        // 확인을 마치고 추천 생성 같은 뒤처리만 남은 작업도 끊길 수 있어 복귀 때 이어서 합니다.
        if isRunning(Work.generation) { interruptedGeneration = true }
        cancel(Work.generation)
        dispatch(.generation(.paused))
    }

    /// 확인 중이던 결과가 있으면 같은 결과로 다시 확인하고, 없으면 새 차례 예산으로 이어받습니다. POST는 다시 보내지 않습니다.
    func resumeGeneration() async {
        isInBackground = false
        let interrupted = interruptedGeneration
        interruptedGeneration = false
        await awaitDispatchedEvents()
        guard !isRunning(Work.generation) else { return }
        guard let progress = state.generationProgress, progress.isPaused else {
            if interrupted, !isRunning(Work.choices) { await generateChoicesIfNeeded() }
            return
        }
        let step: ChatGenerationStep =
            progress.settling.map(ChatGenerationStep.settle)
            ?? .follow(first: nil, knownGenerationId: progress.generationId)
        runGeneration(from: step, context: progress.context)
        dispatch(.generation(.resumed))
    }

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
        // 아는 잔액이 확실히 모자라면 입력을 건드리지 않고 이프 부족을 알립니다. 막힌 전송은 전송 이벤트로 세지 않습니다.
        if isKnownCreditShort {
            openCreditShortage()
            return
        }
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

    /// 진행 블록을 열고 생성을 따라가 결과를 확인합니다.
    /// - Parameters:
    ///   - first: 첫 연결 요청입니다. 진입 때 이어받기면 `nil`입니다.
    ///   - knownGenerationId: 이미 아는 생성 ID입니다.
    func startGeneration(
        _ view: ChatGenerationView,
        first: ChatStreamRequest?,
        knownGenerationId: String? = nil,
        context: ChatGenerationContext
    ) {
        let step = ChatGenerationStep.follow(first: first, knownGenerationId: knownGenerationId)
        guard runGeneration(from: step, context: context) else { return }
        // 기다리던 실시간 이미지 안내는 이 생성이 끝난 뒤 다시 잽니다.
        cancel(Work.imageGuide)
        let progress = ChatGenerationProgress(context: context, generationId: knownGenerationId)
        dispatch(.generation(.started(view, progress, clearsComposer: first != nil && view.kind == .continue)))
        // 백그라운드에서 상세를 받아 이어받기를 시작했으면 복귀 때 새 차례 예산으로 다시 시작하게 곧바로 끊습니다.
        if isInBackground { pauseGeneration() }
    }

    /// 생성 작업입니다. 확인 단계가 아직 따라가지 않은 생성을 찾으면 같은 작업에서 새 라운드로 이어받습니다.
    @discardableResult
    private func runGeneration(from step: ChatGenerationStep, context: ChatGenerationContext) -> Bool {
        let follower = ChatGenerationFollower(chatId: chatId, streams: streams, details: details, clock: clock)
        let settler = ChatSettler(
            chatId: chatId,
            details: details,
            clock: clock,
            analytics: analytics,
            trials: trials,
            realtimeImage: state.realtimeImageEnabled
        )
        return launch(Work.generation) { [weak self] output throws(CancellationError) in
            var (step, context) = (step, context)
            var restoredFilled: ChatFilledSuggestion?
            while true {
                let settling: ChatSettlingResult
                switch step {
                case .follow(let first, let knownId):
                    let (result, followedId) = try await follower.follow(first: first, knownGenerationId: knownId) {
                        event in
                        await output.send(.generation(Self.event(for: event)))
                    }
                    settling = ChatSettlingResult(result: result, followedGenerationId: followedId)
                    await output.send(.generation(.settling(settling)))
                case .settle(let pending):
                    settling = pending
                }
                // 결과를 확인하는 동안 Store를 붙들지 않아 방을 떠나면 작업과 함께 취소됩니다.
                let outcome = try await settler.settle(
                    settling.result,
                    followedGenerationId: settling.followedGenerationId,
                    context: context,
                    output: output
                )
                if outcome.restored, restoredFilled == nil { restoredFilled = context.filled }
                // 뒤이은 취소가 시트를 건너뛰지 않게 판정한 자리에서 엽니다. 복귀는 402였는지 알 수 없습니다.
                if outcome.creditShort { await self?.openCreditShortage() }
                // 다음 라운드의 진행 블록은 확인 단계가 결과와 함께 열었습니다.
                guard let next = outcome.next else { break }
                (step, context) = (.follow(first: nil, knownGenerationId: next.generating.generationId), next.context)
            }
            // 끊긴 작업의 뒤처리는 복귀가 이어서 합니다.
            guard !Task.isCancelled else { return }
            await self?.settled(restoringFilled: restoredFilled)
            await self?.generationSettled(kind: context.kind)
        }
    }

    private nonisolated static func event(for event: ChatStreamEvent) -> ChatGenerationEvent {
        switch event {
        case .started(let generationId): .restarted(generationId: generationId)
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
            // 쓰던 입력이 있으면 바꿀지 먼저 묻습니다. 채우기 이벤트는 실제로 채울 때(`fill(at:)`) 한 번 보냅니다.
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

    /// 추천 조작의 Event입니다. 생성 중에는 상세와 입력을 바꾸지 않습니다.
    nonisolated static func reduceSuggestions(_ state: inout ChatRoomState, _ event: ChatRoomEvent) {
        switch event {
        case .choicesProgressChanged(let progress):
            state.choicesProgress = progress
        case .choicesLoaded(let detail):
            guard !state.isGenerating else { return }
            state.detail = detail
            state.choicesProgress = nil
        case .suggestionFilled(let text):
            guard !state.isGenerating else { return }
            state.composer.fill(with: text)
            state.pendingFill = nil
        case .fillConfirmationChanged(let position):
            state.pendingFill = position
        default:
            break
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

/// 진행 블록의 표시입니다. 받은 조각을 도착 순서대로 쌓습니다.
public struct ChatGenerationView: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case `continue`
        case regenerate(turnId: Int64)
        case edit(turnId: Int64)
    }

    public let kind: Kind
    /// 이어쓰기와 입력 수정에서 보일 사용자 입력입니다.
    public let userInput: String?
    /// 요청을 시작할 때 고정한 실시간 이미지 설정입니다. 대기 모양을 고릅니다.
    public let realtimeImage: Bool
    public internal(set) var pieces: [ChatStreamPiece] = []

    public init(kind: Kind, userInput: String?, realtimeImage: Bool) {
        self.kind = kind
        self.userInput = userInput
        self.realtimeImage = realtimeImage
    }

    /// 서버가 만들고 있는 생성의 표시입니다. 대상 턴이 없는 재생성과 입력 수정은 이어쓰기처럼 목록 끝에 그립니다.
    /// 서버가 실시간 이미지 여부를 알려 주지 않아 지금 설정으로 대기 모양만 고릅니다.
    init(resuming generating: GeneratingTurn, realtimeImage: Bool) {
        let input = generating.userInput
        switch (generating.kind, generating.targetTurnId) {
        case (.regenerate, let target?):
            self.init(kind: .regenerate(turnId: target), userInput: nil, realtimeImage: realtimeImage)
        case (.edit, let target?):
            self.init(kind: .edit(turnId: target), userInput: input, realtimeImage: realtimeImage)
        default:
            self.init(kind: .continue, userInput: input, realtimeImage: realtimeImage)
        }
    }

    /// 진행 조각을 확정 본문(`ManyakPassage.segments`)과 같은 조각으로 바꿉니다.
    ///
    /// 서버는 본문의 이미지 마커 줄만 이미지 이벤트로 바꿔 보내 앞뒤 빈 줄이 글자 조각에 남습니다. 확정 본문처럼 이미지 앞
    /// 줄바꿈과 이미지 뒤 빈 줄을 버려 이미지 위아래 간격을 조각 사이 간격 하나로 둡니다. 끝의 줄바꿈도 다음 글자가 오기 전에는
    /// 빈 줄로 그리지 않습니다.
    var segments: [ManyakPassageSegment] {
        var segments: [ManyakPassageSegment] = []
        for piece in pieces {
            switch piece {
            case .text(let text):
                var text = Substring(text)
                if segments.isEmpty || segments.last.map(\.isImage) == true {
                    text = text.drop(while: \.isNewline)
                }
                while text.last?.isNewline == true { text = text.dropLast() }
                if !text.isEmpty { segments.append(.text(String(text))) }
            case .image(let name, let url):
                segments.append(.characterImage(name: name, url: url))
            }
        }
        return segments
    }

    /// 진행 조각의 이미지 주소입니다. 받을 때 허용 주소만 조각으로 남깁니다.
    var imageURLs: [URL] {
        pieces.compactMap { piece in
            if case .image(_, let url) = piece { ManyakImageURL.characterImage(url) } else { nil }
        }
    }

    mutating func append(token: String) {
        guard !token.isEmpty else { return }
        if case .text(let text) = pieces.last {
            pieces[pieces.count - 1] = .text(text + token)
        } else {
            pieces.append(.text(token))
        }
    }
}

/// 진행 응답의 조각입니다. 이미지 다음의 글자는 새 글자 조각으로 시작합니다.
public enum ChatStreamPiece: Equatable, Sendable {
    case text(String)
    case image(name: String, url: String)
}

extension ChatRoomState {
    /// 확정 본문이나 진행 조각에 이 그림이 있는지입니다. 뷰어는 본문에 있는 그림만 엽니다.
    /// 재생성과 입력 수정이 잠시 숨긴 턴의 그림도 본문에 있는 것으로 봅니다.
    func showsImage(_ url: URL) -> Bool {
        generation?.imageURLs.contains(url) == true || detail?.contains(imageURL: url) == true
    }

    /// 상세가 바뀌거나 생성이 끝난 뒤 본문에 그 그림이 없으면 뷰어를 닫습니다. 뷰어를 연 Event가 그림을 지운 Event보다
    /// 늦게 반영된 경우도 여기서 닫습니다. 다시 연결해 진행 조각을 처음부터 받는 동안은 같은 그림이 곧 다시 오므로
    /// 닫지 않고, 글자 조각마다 본문 전체를 다시 나누지도 않습니다.
    mutating func closeViewerIfImageGone(since previous: ChatRoomState) {
        guard let url = imageViewerURL,
            url != previous.imageViewerURL || detail != previous.detail
                || (generation == nil) != (previous.generation == nil),
            !showsImage(url)
        else { return }
        imageViewerURL = nil
    }
}

extension ManyakPassageSegment {
    fileprivate var isImage: Bool {
        if case .text = self { false } else { true }
    }
}
