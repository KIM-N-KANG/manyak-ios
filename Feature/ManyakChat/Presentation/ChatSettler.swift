import Foundation
import ManyakAnalytics
import ManyakCommon

/// 생성 결과를 확인합니다. Store를 붙들지 않도록 필요한 의존만 값으로 가집니다.
struct ChatSettler: Sendable {
    /// 확인 결과입니다.
    struct Outcome: Sendable {
        /// 보낸 입력을 되살렸는지입니다.
        var restored = false
        /// 서버가 이프 부족으로 시작을 거절했습니다. Store가 이프 부족 시트를 엽니다.
        var creditShort = false
        /// 상세에서 찾은, 아직 따라가지 않은 생성과 그 라운드의 판정 기준입니다. 같은 작업에서 새 라운드로 이어받습니다.
        var next: (generating: GeneratingTurn, context: ChatGenerationContext)?
    }

    /// 확정용 상세를 다시 읽는 간격입니다. 즉시, 1초, 2초, 4초입니다.
    static let retryDelays: [Duration] = [.zero, .seconds(1), .seconds(2), .seconds(4)]

    let chatId: String
    let details: any ChatDetailSource
    let clock: any AppClock
    let analytics: any AnalyticsTracking
    let trials: (any TrialsAccess)?
    /// 이어받는 진행 블록의 대기 모양입니다.
    let realtimeImage: Bool

    /// 끝난 방식에 따라 상세를 읽어 확정하거나 되돌립니다. 이프 부족 말고는 모두 상세로 확인합니다.
    ///
    /// 상세를 읽은 뒤의 반영은 메인 액터에서 한 번에 합니다. 백그라운드 중단이 반영 도중에 끼면 확정만 닿고
    /// 안내나 다음 라운드가 빠지므로, 중단은 반영 전이나 뒤에만 일어나게 합니다.
    /// - Parameter followedGenerationId: 이번 라운드에서 따라간 생성입니다. 상세에 같은 생성이 아직 진행 중이면 다시 따라가지 않습니다.
    func settle(
        _ result: ChatFollowResult,
        followedGenerationId: String?,
        context: ChatGenerationContext,
        output: MviOutput<ChatRoomEvent, ChatRoomEffect>
    ) async throws(CancellationError) -> Outcome {
        if case .rejected(402) = result {
            return await creditShortage(context: context, output: output)
        }
        let detail = try await loadDetailWithRetry()
        return await apply(result, detail: detail, followed: followedGenerationId, context: context, output: output)
    }

    @MainActor
    private func creditShortage(
        context: ChatGenerationContext,
        output: MviOutput<ChatRoomEvent, ChatRoomEffect>
    ) -> Outcome {
        output.send(.generation(.cleared(nil, restoring: context.restoring)))
        return Outcome(restored: context.restoring != nil, creditShort: true)
    }

    @MainActor
    private func apply(
        _ result: ChatFollowResult,
        detail: ChatDetail?,
        followed followedGenerationId: String?,
        context: ChatGenerationContext,
        output: MviOutput<ChatRoomEvent, ChatRoomEffect>
    ) -> Outcome {
        guard let detail else {
            switch result {
            case .completed, .failed:
                output.send(.generation(.roomFailed))
                return Outcome()
            case .rejected, .unknown:
                return fail(nil, context: context, output: output)
            }
        }
        if let generating = detail.generatingTurn, let id = generating.generationId, id != followedGenerationId {
            let outcome = resume(generating, in: detail, after: result, context: context, output: output)
            if let next = outcome.next {
                let view = ChatGenerationView(resuming: next.generating, realtimeImage: realtimeImage)
                let progress = ChatGenerationProgress(context: next.context, generationId: next.generating.generationId)
                output.send(.generation(.started(view, progress)))
            }
            return outcome
        }
        switch result {
        case .completed:
            confirm(detail, output: output)
            return Outcome()
        case .failed:
            return fail(detail, context: context, failed: followedGenerationId, output: output)
        case .rejected(let status):
            let restoring = restorable(context, in: detail)
            output.send(.generation(.cleared(detail, restoring: restoring)))
            // 409는 서버가 받지 않은 요청이라 안내 없이 최신 상태만 보입니다.
            if status != 409 { showStreamFailure(context: context, output: output) }
            return Outcome(restored: restoring != nil)
        case .unknown:
            return settleUnknown(detail, context: context, output: output)
        }
    }

    /// 아직 따라가지 않은 생성이 진행 중입니다. 끝난 방식대로 이번 요청을 마무리한 뒤 그 생성을 이어받습니다.
    /// 결과를 모르거나 거절된 이어쓰기는 진행 중인 생성이 보낸 입력과 같으면 그 요청으로 보고 판정 기준을 그대로 넘깁니다.
    @MainActor
    private func resume(
        _ generating: GeneratingTurn,
        in detail: ChatDetail,
        after result: ChatFollowResult,
        context: ChatGenerationContext,
        output: MviOutput<ChatRoomEvent, ChatRoomEffect>
    ) -> Outcome {
        let resuming = ChatGenerationContext(resuming: generating, in: detail)
        let isSent = Self.isSent(generating, context: context)
        switch result {
        case .completed:
            confirm(detail, output: output)
            return Outcome(next: (generating, resuming))
        case .failed:
            let outcome = fail(detail, context: context, output: output)
            return Outcome(restored: outcome.restored, next: (generating, isSent ? context : resuming))
        case .rejected where !isSent:
            let restoring = restorable(context, in: detail)
            output.send(.generation(.cleared(detail, restoring: restoring)))
            return Outcome(restored: restoring != nil, next: (generating, resuming))
        case .rejected, .unknown:
            output.send(.generation(.cleared(detail, restoring: nil)))
            return Outcome(next: (generating, isSent ? context : resuming))
        }
    }

    /// 진행 중인 생성이 이번에 보낸 이어쓰기 입력과 같은지입니다.
    private static func isSent(_ generating: GeneratingTurn, context: ChatGenerationContext) -> Bool {
        context.kind == .continue && generating.kind == .continue
            && generating.userInput == context.restoring?.userInput
    }

    /// 입력칸에 되살릴 보낸 입력입니다. 서버에는 중복 전송을 가리는 키가 없어, 서버가 이미 받은 입력을 되살려 다시 보내면
    /// 새 턴으로 저장되고 다시 과금됩니다. 그래서 상세에 같은 입력의 이어쓰기가 진행 중이거나 보낸 뒤 저장된 턴에 같은
    /// 입력이 있으면 되살리지 않습니다. 상세를 못 읽었으면 되살립니다. 다시 보낼 때 실리는 낡은 `lastTurnId`를 서버가
    /// 과금 없이 409로 거절합니다.
    /// - Parameter failedGenerationId: 서버가 `error`로 끝낸 생성입니다. 서버는 환불한 뒤에 생성 잠금을 풀어 상세에 잠시
    ///   진행 중으로 남을 수 있으므로 받은 것으로 세지 않습니다.
    private func restorable(
        _ context: ChatGenerationContext,
        in detail: ChatDetail?,
        failed failedGenerationId: String? = nil
    ) -> ChatComposerDraft? {
        guard let detail, let sent = context.restoring?.userInput, context.kind == .continue else {
            return context.restoring
        }
        let running = detail.generatingTurn.flatMap {
            failedGenerationId != nil && $0.generationId == failedGenerationId ? nil : $0
        }
        let held =
            running.map { Self.isSent($0, context: context) } == true
            || detail.turns.dropFirst(context.baseTurnCount).contains { $0.userInput == sent }
        return held ? nil : context.restoring
    }

    /// 결과를 모르면 상세로 가립니다. 이어쓰기는 확정 턴이 늘었으면 완료, 재생성은 확정 본문을 그대로 보이고,
    /// 입력 수정은 대상 턴이 사라졌으면 완료입니다. 따라가던 생성이 상세에 그대로 진행 중이면 다시 따라가지 않고 실패입니다.
    @MainActor
    private func settleUnknown(
        _ detail: ChatDetail,
        context: ChatGenerationContext,
        output: MviOutput<ChatRoomEvent, ChatRoomEffect>
    ) -> Outcome {
        let stillGenerating = detail.generatingTurn != nil
        switch context.kind {
        case .continue where !stillGenerating && detail.turns.count > context.baseTurnCount:
            confirm(detail, output: output)
            return Outcome()
        case .edit(let target) where !stillGenerating && !detail.turns.contains(where: { $0.id == target }):
            confirm(detail, output: output)
            return Outcome()
        case .regenerate where !stillGenerating:
            // 생성 ID 없이 끝난 재생성은 성공과 실패를 가릴 수 없어 안내 없이 확정 본문을 보입니다.
            output.send(.generation(.confirmed(detail)))
            return Outcome()
        default:
            return fail(detail, context: context, output: output)
        }
    }

    @MainActor
    private func fail(
        _ detail: ChatDetail?,
        context: ChatGenerationContext,
        failed failedGenerationId: String? = nil,
        output: MviOutput<ChatRoomEvent, ChatRoomEffect>
    ) -> Outcome {
        let restoring = restorable(context, in: detail, failed: failedGenerationId)
        output.send(.generation(.cleared(detail, restoring: restoring)))
        showStreamFailure(context: context, output: output)
        return Outcome(restored: restoring != nil)
    }

    @MainActor
    private func confirm(_ detail: ChatDetail, output: MviOutput<ChatRoomEvent, ChatRoomEffect>) {
        output.send(.generation(.confirmed(detail)))
        // 완료한 턴이 체험 한 회를 썼을 수 있어 비용 표시가 낡은 값을 보지 않게 다시 읽습니다.
        if let trials {
            Task { try? await trials.refresh() }
        }
    }

    @MainActor
    private func showStreamFailure(
        context: ChatGenerationContext,
        output: MviOutput<ChatRoomEvent, ChatRoomEffect>
    ) {
        guard !Task.isCancelled else { return }
        analytics.track(.chatStreamErrorShown(chatId: chatId, turnNumber: context.turnNumber))
        output.emit(.streamFailed)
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
