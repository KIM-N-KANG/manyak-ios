import Foundation
import ManyakAnalytics
import ManyakCommon
import ManyakNetwork

extension GeneralCreateStore {
    // MARK: 열기

    /// 반려나 실패한 제출본만 폼으로 엽니다. 검토 중이면 제작 탭으로, 승인됐으면 만들어진 스토리로 보냅니다.
    func loadSubmission(_ submissionId: String) {
        launch(Work.load, policy: .restart) { [catalog, stories] output throws(CancellationError) in
            async let catalogResult = catalog.genres(query: "")
            let detail = try await stories.submission(id: submissionId)
            await output.send(.catalogLoaded(try? await catalogResult.get()))
            guard case .success(let submission) = detail else {
                await output.emit(.toast(CreateText.text("general_editor_load_failed")))
                await output.emit(.close)
                return
            }
            switch submission.review.status {
            case .approved:
                if let storyId = submission.storyId {
                    await output.emit(.openStory(storyId: storyId, chatId: nil))
                } else {
                    await output.emit(.toast(CreateText.text("general_editor_load_failed")))
                    await output.emit(.close)
                }
            case .pending:
                await output.emit(.toast(CreateText.text("general_editor_pending")))
                await output.emit(.close)
            case .rejected, .failed:
                let restored = GeneralStoryRestore.restore(submission.content, matchByPosition: true)
                await output.send(.restored(restored, editBase: nil, review: submission.review))
            }
        }
    }

    /// 수정 폼을 읽어 엽니다. 아직 승인되지 않은 수정 제출본이 있으면 그 입력과 상태로 엽니다.
    func loadEdit(_ storyId: String) {
        launch(Work.load, policy: .restart) { [catalog, stories] output throws(CancellationError) in
            async let catalogResult = catalog.genres(query: "")
            let result = try await stories.editForm(storyId: storyId)
            await output.send(.catalogLoaded(try? await catalogResult.get()))
            guard case .success(let edit) = result else {
                await output.emit(.toast(CreateText.text("general_editor_load_failed")))
                await output.emit(.close)
                return
            }
            let restored = GeneralStoryRestore.restore(edit.content, matchByPosition: false)
            let base = GeneralEditBase(
                storyId: storyId,
                restored: restored,
                content: edit.content,
                sendAll: edit.review?.canResubmit ?? false
            )
            await output.send(.restored(restored, editBase: base, review: edit.review))
        }
    }

    // MARK: 닫기

    func handleClose(_ intent: GeneralCreateIntent) async {
        switch intent {
        case .close:
            await awaitDispatchedEvents()
            if let warning = state.exitWarning {
                dispatch(.exitPromptChanged(warning))
                return
            }
        case .confirmClose:
            dispatch(.exitPromptChanged(nil))
        default:
            dispatch(.exitPromptChanged(nil))
            return
        }
        stopReviewPolling()
        emit(.close)
    }

    // MARK: 등록

    func submit() async {
        await awaitDispatchedEvents()
        guard state.canRegister, !isRunning(Work.submit) else { return }
        if let base = state.editBase, base.isUnchanged(state.form) {
            // 바꾼 것이 없으면 보내지 않고 진입한 화면으로 돌아갑니다.
            emit(.close)
            return
        }
        validationCount += 1
        if let first = state.firstError() {
            dispatch(.validationFailed(first, sequence: validationCount))
            return
        }
        // 제공 장르를 확인하지 못했거나 회원을 모르면 보내지 않습니다. 카탈로그는 다시 받습니다.
        // 수정은 장르를 보낼 때만 카탈로그가 있어야 합니다.
        let needsCatalog = state.editBase.map { $0.patch(state.form).genres != nil } ?? true
        guard state.genre.catalog != nil || !needsCatalog, let ownerId = records.memberId else {
            if state.genre.catalog == nil { await handleGenre(.retryGenres) }
            if entry.mode == .create { analytics.track(.generalCreateRegisterErrorShown(status: 0)) }
            emit(.toast(Self.failureText(nil, mode: entry.mode)))
            return
        }
        let form = state.form
        dispatch(.submitting)
        switch entry {
        case .create:
            if let submissionId = state.resubmissionId {
                resubmit(submissionId, form: form, ownerId: ownerId)
            } else {
                register(form, ownerId: ownerId)
            }
        case .resubmission(let submissionId): resubmit(submissionId, form: form, ownerId: ownerId)
        case .edit(let storyId):
            guard let base = state.editBase else { return }
            update(storyId, base: base, form: form, ownerId: ownerId)
        }
    }

    private func register(_ form: GeneralStoryForm, ownerId: String) {
        launch(Work.submit) { [weak self, stories, analytics, clock, draftId] output throws(CancellationError) in
            guard let self else { return }
            await self.saver.suspend()
            let result = try await stories.register(GeneralStoryRequest(form: form, draftId: draftId))
            let acceptedAt = clock.continuousNow()
            guard await self.records.memberId == ownerId else {
                // 기다리는 동안 다른 회원이 되었으면 이전 회원의 결과를 보이지 않고, 같은 입력을 다시 보내지 않게 잠가 둡니다.
                await output.send(.submitFinished(.uncertain, form: form))
                return
            }
            let submission: GeneralCreateState.Submission
            switch result {
            case .success(let submissionId):
                analytics.track(.generalCreateCompleted(submissionId: submissionId, form: form))
                await self.setAcceptedAt(acceptedAt)
                submission = await self.recordAcceptance(submissionId, ownerId: ownerId)
            case .failure(let error):
                analytics.track(.generalCreateRegisterErrorShown(status: error.httpStatus))
                // 결과를 모르면 폼 위 안내가 남으므로 토스트를 겹쳐 띄우지 않습니다.
                submission = Self.isUncertain(error) ? .uncertain : .idle
                if submission == .idle { await output.emit(.toast(Self.failureText(error, mode: .create))) }
            }
            if submission == .idle { await self.saver.resume() }
            await output.send(.submitFinished(submission, form: form))
            if case .reviewing(let submissionId) = submission {
                await self.beginReview(submissionId, acceptedAt: acceptedAt, ownerId: ownerId, form: form)
            }
        }
    }

    /// 같은 제출본으로 전체 입력을 다시 보냅니다. 신규 등록과 달리 응답을 받지 못하면 실패로 알리고 입력을 다시 엽니다.
    private func resubmit(_ submissionId: String, form: GeneralStoryForm, ownerId: String) {
        launch(Work.submit) { [weak self, stories, clock] output throws(CancellationError) in
            guard let self else { return }
            let result = try await stories.resubmit(
                id: submissionId,
                request: GeneralStoryRequest(form: form, draftId: nil)
            )
            let acceptedAt = clock.continuousNow()
            guard await self.records.memberId == ownerId else {
                await output.send(.submitFinished(.uncertain, form: form))
                return
            }
            switch result {
            case .success(let accepted):
                await self.accepted(accepted, acceptedAt: acceptedAt, ownerId: ownerId, form: form, output: output)
            case .failure(let error):
                await output.emit(.toast(Self.failureText(error, mode: .resubmission)))
                await output.send(.submitFinished(.idle, form: form))
            }
        }
    }

    /// 표지를 지울 일이 있으면 먼저 지우고 바뀐 필드만 PATCH합니다. 응답 상태로 바로 반영과 검수 접수를 나눕니다.
    private func update(_ storyId: String, base: GeneralEditBase, form: GeneralStoryForm, ownerId: String) {
        launch(Work.submit) { [weak self, stories, analytics, clock] output throws(CancellationError) in
            guard let self else { return }
            var base = base
            if base.deletesCover(form) {
                if case .failure(let error) = try await stories.deleteCover(storyId: storyId) {
                    await output.emit(.toast(Self.failureText(error, mode: .edit)))
                    await output.send(.submitFinished(.idle, form: form))
                    return
                }
                base.coverDeleted()
                await output.send(.coverDeleted)
            }
            let patch = base.patch(form)
            guard !patch.isEmpty else {
                // 보낼 필드가 없습니다. 표지만 지웠거나 서버가 그대로 두는 값(빈 주인공 이름)만 바꿨습니다.
                analytics.track(.storyEditCompleted(storyId: storyId))
                await self.records.notifySubmissionChanged()
                await output.emit(.toast(CreateText.text("general_editor_updated")))
                await output.emit(.close)
                return
            }
            let result = try await stories.update(storyId: storyId, patch: patch)
            let acceptedAt = clock.continuousNow()
            guard await self.records.memberId == ownerId else {
                await output.send(.submitFinished(.uncertain, form: form))
                return
            }
            switch result {
            case .success(.updated):
                analytics.track(.storyEditCompleted(storyId: storyId))
                await self.records.notifySubmissionChanged()
                await output.emit(.toast(CreateText.text("general_editor_updated")))
                await output.emit(.close)
            case .success(.accepted(let submissionId)):
                analytics.track(.storyEditCompleted(storyId: storyId))
                let submitted = base.submitted(form, patch: patch)
                await self.accepted(
                    submissionId,
                    acceptedAt: acceptedAt,
                    ownerId: ownerId,
                    form: form,
                    submitted: submitted,
                    output: output
                )
            case .failure(.server(status: 409, _, _)):
                // 다른 곳에서 이미 수정을 보내 검토 중입니다. 폼을 다시 읽어 검토 중이면 잠급니다.
                await output.emit(.toast(CreateText.text("general_editor_pending")))
                let review = try? await stories.editForm(storyId: storyId).get().review
                if let review, review.status == .pending {
                    await output.send(.submitFinished(.reviewing(submissionId: review.submissionId), form: form))
                } else {
                    await output.send(.submitFinished(.idle, form: form))
                }
            case .failure(let error):
                await output.emit(.toast(Self.failureText(error, mode: .edit)))
                await output.send(.submitFinished(.idle, form: form))
            }
        }
    }

    /// 재제출과 수정 접수입니다. 제작 탭에 알리고 결과 조회를 시작합니다.
    private func accepted(
        _ submissionId: String,
        acceptedAt: ContinuousClock.Instant,
        ownerId: String,
        form: GeneralStoryForm,
        submitted: GeneralRestoredForm? = nil,
        output: MviOutput<GeneralCreateEvent, GeneralCreateEffect>
    ) {
        records.notifySubmissionChanged()
        output.emit(.toast(CreateText.text("general_editor_reviewing")))
        output.send(.submitFinished(.reviewing(submissionId: submissionId), form: form))
        beginReview(submissionId, acceptedAt: acceptedAt, ownerId: ownerId, form: form, submitted: submitted)
    }

    private func setAcceptedAt(_ instant: ContinuousClock.Instant) {
        acceptedAt = instant
    }

    /// 접수를 기기에 남깁니다. 실패하면 잠시 뒤 다시 시도하고 끝내 남기지 못하면 다시 시도할 수 있게 둡니다.
    func recordAcceptance(_ submissionId: String, ownerId: String) async -> GeneralCreateState.Submission {
        for attempt in 1...Self.acceptanceAttempts {
            if await records.recordGeneralAcceptance(draftId: draftId, submissionId: submissionId, ownerId: ownerId) {
                emit(.toast(CreateText.text("general_editor_reviewing")))
                return .reviewing(submissionId: submissionId)
            }
            if attempt < Self.acceptanceAttempts { try? await clock.sleep(for: Self.acceptanceRetryDelay) }
        }
        return .acceptanceFailed(submissionId: submissionId)
    }

    // MARK: 검수 결과

    func beginReview(
        _ submissionId: String,
        acceptedAt: ContinuousClock.Instant,
        ownerId: String,
        form: GeneralStoryForm,
        submitted: GeneralRestoredForm? = nil
    ) {
        stopReviewPolling()
        pendingReview = PendingReview(
            submissionId: submissionId,
            acceptedAt: acceptedAt,
            ownerId: ownerId,
            submitted: submitted
                ?? GeneralRestoredForm(form: form, characterLinks: form.supporting.map(\.id), startServerIds: [:])
        )
        updateReviewPolling()
    }

    /// 화면이 보이고 앱이 앞에 있는 동안만 조회합니다. 숨겨지면 멈추고 다시 보이면 남은 시간만 조회합니다.
    func updateReviewPolling() {
        guard let review = pendingReview, isVisible, isForeground else {
            stopReviewPolling()
            return
        }
        guard !isRunning(Work.review) else { return }
        watch?.begin(review.submissionId)
        watchedSubmissionId = review.submissionId
        launch(Work.review) { [weak self, stories, clock] output throws(CancellationError) in
            let outcome = try await Self.poll(review, stories: stories, clock: clock)
            await self?.finishReview(outcome, review: review, output: output)
        }
    }

    func stopReviewPolling() {
        cancel(Work.review)
        if let watchedSubmissionId { watch?.end(watchedSubmissionId) }
        watchedSubmissionId = nil
    }

    /// 1초 기다린 뒤 조회합니다. 검토 중이거나 조회가 실패하면 상한까지 계속합니다.
    private nonisolated static func poll(
        _ review: PendingReview,
        stories: any GeneralStoryRequests,
        clock: any AppClock
    ) async throws(CancellationError) -> ReviewOutcome {
        while true {
            let elapsed = clock.continuousNow() - review.acceptedAt
            guard elapsed < reviewLimit else { return .timedOut }
            try await clock.sleep(for: min(reviewInterval, reviewLimit - elapsed))
            guard clock.continuousNow() - review.acceptedAt < reviewLimit else { return .timedOut }
            if case .success(let submission) = try await stories.submission(id: review.submissionId),
                submission.review.status != .pending
            {
                return .finished(submission)
            }
        }
    }

    private func finishReview(
        _ outcome: ReviewOutcome,
        review: PendingReview,
        output: MviOutput<GeneralCreateEvent, GeneralCreateEffect>
    ) {
        // 결과를 받은 직후 화면이 숨었으면 결과를 버리지 않고 다시 보일 때 남은 시간만 조회합니다.
        guard !Task.isCancelled else { return }
        if let watchedSubmissionId { watch?.end(watchedSubmissionId) }
        watchedSubmissionId = nil
        pendingReview = nil
        guard records.memberId == review.ownerId else {
            // 다른 회원이 되었으면 이전 회원의 결과를 보이지 않고 같은 입력을 다시 보내지 않게 잠가 둡니다.
            output.send(.submitFinished(.uncertain, form: review.submitted.form))
            return
        }
        let mode = entry.mode
        if mode != .edit {
            let result =
                if case .finished(let submission) = outcome { submission.review.status.rawValue.lowercased() } else {
                    "timeout"
                }
            analytics.track(.generalCreateReviewResultShown(submissionId: review.submissionId, result: result))
        }
        guard case .finished(let submission) = outcome else {
            // 화면 대기만 끝났고 서버 검수는 계속됩니다. 신규는 제작 탭, 수정은 진입한 화면에서 이어 봅니다.
            output.emit(
                .toast(CreateText.text(mode == .edit ? "general_editor_timeout_edit" : "general_editor_timeout_create"))
            )
            output.emit(.close)
            return
        }
        watch?.didShow(review.submissionId, status: submission.review.status.rawValue)
        switch submission.review.status {
        case .approved where mode == .edit:
            records.notifySubmissionChanged()
            output.emit(.toast(CreateText.text("general_editor_updated")))
            output.emit(.close)
        case .approved:
            records.notifySubmissionChanged()
            approve(storyId: submission.storyId)
        case .rejected, .failed:
            validationCount += 1
            output.emit(.toast(CreateText.text("general_editor_rejected_toast")))
            output.send(.reviewRejected(submission.review, submitted: review.submitted, sequence: validationCount))
        case .pending:
            break
        }
    }

    /// 승인된 신규 스토리로 채팅을 만들고 상세와 채팅방을 엽니다. 채팅을 만들지 못하면 상세만 엽니다.
    private func approve(storyId: String?) {
        guard let storyId else {
            emit(.close)
            return
        }
        launch(Work.approve) { [chats] output throws(CancellationError) in
            var chatId: String?
            if let chats {
                switch try await chats.startChat(storyId: storyId, startSettingId: nil, personaId: nil) {
                case .success(let id): chatId = id
                case .failure: await output.emit(.toast(CreateText.text("general_editor_chat_failed")))
                }
            }
            await output.emit(.openStory(storyId: storyId, chatId: chatId))
        }
    }

    private nonisolated static func failureText(_ error: DomainError?, mode: GeneralFormMode) -> String {
        switch error {
        case .server(_, "IMAGES_TOO_LARGE", _)?: CreateText.text("general_editor_images_too_large")
        case .server(_, "UPLOAD_NOT_FOUND", _)?: CreateText.text("general_editor_upload_not_found")
        case .server(409, _, _)?: CreateText.text("general_editor_pending")
        default:
            CreateText.text(mode == .edit ? "general_editor_update_failed" : "general_editor_register_failed")
        }
    }

    /// 요청이 서버에 닿았는지 모르는 실패입니다. 신규 등록은 자동으로 다시 보내지 않습니다.
    private nonisolated static func isUncertain(_ error: DomainError) -> Bool {
        switch error {
        case .network, .serialization: true
        case .server(let status, _, _): status >= 500
        default: false
        }
    }
}

extension GeneralFormEntry {
    var mode: GeneralFormMode {
        switch self {
        case .create: .create
        case .resubmission: .resubmission
        case .edit: .edit
        }
    }
}

extension GeneralEditBase {
    /// PATCH로 보낸 뒤 서버가 검수하는 입력의 인물 순서입니다. 인물을 보냈으면 폼 인물 뒤에 폼 밖 인물이 오고,
    /// 보내지 않았으면 서버의 기존 순서입니다.
    func submitted(_ form: GeneralStoryForm, patch: GeneralStoryPatch) -> GeneralRestoredForm {
        let links: [String?] =
            patch.characters == nil
            ? characters.map(\.formId)
            : form.supporting.map(\.id) + characters.filter { $0.formId == nil }.map { _ in nil }
        return GeneralRestoredForm(form: form, characterLinks: links, startServerIds: startServerIds)
    }
}

extension DomainError {
    /// 분석에 싣는 HTTP 상태입니다. 응답이 없으면 0입니다.
    fileprivate var httpStatus: Int {
        if case .server(let status, _, _) = self { status } else { 0 }
    }
}
