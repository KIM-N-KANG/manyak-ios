import ManyakAnalytics
import ManyakCommon
import ManyakReport

/// 카드 옵션(수정, 신고, 삭제)이 쓰는 의존입니다. 앱 조립이 한 번 만들어 제작 탭 Store에 넘깁니다.
@MainActor
public struct StudioOptionServices {
    let deletion: any StoryDeletion
    let reports: StoryReportSubmitter

    public init(deletion: any StoryDeletion, reports: StoryReportSubmitter) {
        self.deletion = deletion
        self.reports = reports
    }
}

extension StudioStore {
    func handleCard(_ intent: StudioCardIntent) async {
        // 삭제와 신고는 State로 판단하므로 앞 입력의 반영을 기다립니다.
        await awaitDispatchedEvents()
        switch intent {
        case .openOptions(let card):
            guard state.deletingCardId != card.id else { return }
            if case .story(let story) = card { analytics.track(.studioStoryOptionsOpened(storyId: story.id)) }
            dispatch(.card(.optionsChanged(card)))
        case .closeOptions:
            dispatch(.card(.optionsChanged(nil)))
        case .choose(let card, let option):
            choose(option, for: card)
        case .confirmDelete(let card):
            dispatch(.card(.deleteConfirmationChanged(nil)))
            delete(card)
        case .cancelDelete:
            dispatch(.card(.deleteConfirmationChanged(nil)))
        case .report(let intent):
            report.handle(intent, state: state.report, store: self) { .card(.report($0)) }
        }
    }

    private func choose(_ option: StudioCardOption, for card: StudioCard) {
        guard state.deletingCardId != card.id, card.options.contains(option) else { return }
        switch (option, card) {
        case (.edit, .story(let story)):
            emit(.editStory(storyId: story.id))
        case (.edit, .submission(let submission)):
            analytics.track(.submissionCardClicked(submission, action: "edit"))
            emit(.openSubmission(submissionId: submission.id))
        case (.report, .story(let story)):
            report.handle(.open(storyId: story.id), state: state.report, store: self) { .card(.report($0)) }
        case (.delete, _):
            guard state.deletingCardId == nil else { return }
            if case .submission(let submission) = card {
                let action = submission.status == .pending ? "cancel" : "delete"
                analytics.track(.submissionCardClicked(submission, action: action))
            }
            dispatch(.card(.deleteConfirmationChanged(card)))
        default:
            break
        }
    }

    /// 한 번에 한 카드만 지웁니다. 성공하면 그 카드만 빼고, 실패하면 잠금을 풀고 알립니다.
    private func delete(_ card: StudioCard) {
        guard !isRunning(Work.delete), !isRunning(Work.deleteSubmission) else { return }
        let started =
            switch card {
            case .story(let story): deleteStory(story.id, card: card)
            case .draft(let draft): discard(draft, card: card)
            case .submission(let submission): deleteSubmission(submission, card: card)
            }
        if started { dispatch(.card(.deleteStarted(cardId: card.id))) }
    }

    /// 이미 없는 스토리(404)도 성공입니다.
    private func deleteStory(_ storyId: String, card: StudioCard) -> Bool {
        let deletion = options.deletion
        let analytics = analytics
        return launch(Work.delete) { [weak self] output throws(CancellationError) in
            switch try await deletion.deleteStory(id: storyId) {
            case .success:
                analytics.track(.studioStoryDeleted(storyId: storyId))
                // 삭제 전에 시작한 조회가 지운 카드를 되살리지 않게 카드를 빼기 전에 그 조회를 끊고 다시 읽습니다.
                await self?.loadStories(.silent)
                await output.send(.card(.deleteFinished(card, removed: true)))
                await output.emit(.showMessage(.storyDeleted))
            case .failure:
                await output.send(.card(.deleteFinished(card, removed: false)))
                await output.emit(.showMessage(.deleteFailed))
            }
        }
    }

    /// 기기 기록과 그 기록이 가린 서버 초안을 함께 지웁니다. 성공은 알리지 않습니다.
    private func discard(_ draft: CreationDraftSummary, card: StudioCard) -> Bool {
        let progress = progress
        let draftId = draft.draftId
        let onServer = draft.onServer
        return launch(Work.delete) { [weak self] output throws(CancellationError) in
            let removed = await progress.discard(draftId: draftId, onServer: onServer)
            // 삭제 전에 시작한 카드 읽기가 지운 카드를 되살리지 않게 카드를 빼기 전에 다시 읽습니다.
            if removed { await self?.loadLocalProgress() }
            await output.send(.card(.deleteFinished(card, removed: removed)))
            if !removed { await output.emit(.showMessage(.deleteFailed)) }
        }
    }

    /// 제출본 목록 조회와 겹치지 않게 진행 중인 조회를 버리고 삭제가 끝난 뒤 다시 읽습니다.
    /// 검토 중에 승인되면 삭제가 409이므로 성공과 실패 모두 서버 목록으로 맞춥니다.
    private func deleteSubmission(_ submission: StorySubmission, card: StudioCard) -> Bool {
        let lists = lists
        let submissionId = submission.id
        let isPending = submission.status == .pending
        let started = launch(Work.deleteSubmission) { [weak self] output throws(CancellationError) in
            if case .success = try await lists.deleteSubmission(id: submissionId) {
                await self?.submissionDeleted(submissionId)
                await output.send(.card(.deleteFinished(card, removed: true)))
                if isPending { await output.emit(.showMessage(.submissionCanceled)) }
            } else {
                await output.send(.card(.deleteFinished(card, removed: false)))
                await output.emit(.showMessage(isPending ? .submissionCancelFailed : .deleteFailed))
            }
            await self?.loadSubmissions(policy: .restart, afterDelete: true)
        }
        if started { cancel(Work.submissions) }
        return started
    }

    /// 지운 제출본은 목록에서 빠져도 승인으로 보지 않고, 대신 여기서 내 스토리를 다시 읽습니다.
    private func submissionDeleted(_ submissionId: String) {
        knownSubmissionIds?.remove(submissionId)
        loadStories(.silent)
    }
}

extension StudioState {
    mutating func reduce(_ event: StudioCardEvent) {
        switch event {
        case .optionsChanged(let card):
            optionsTarget = card
        case .deleteConfirmationChanged(let card):
            pendingDelete = card
        case .deleteStarted(let cardId):
            deletingCardId = cardId
        case .deleteFinished(let card, let removed):
            deletingCardId = nil
            if removed { remove(card) }
        case .report(let event):
            report = report.reduced(event)
        }
    }

    /// 목록을 다시 받은 뒤 열린 시트와 알림창의 카드를 같은 카드의 새 값으로 바꿉니다. 목록에서 빠졌으면 닫습니다.
    mutating func followListedCards() {
        optionsTarget = optionsTarget.flatMap(listed)
        pendingDelete = pendingDelete.flatMap(listed)
    }

    private func listed(_ card: StudioCard) -> StudioCard? {
        switch card {
        case .draft(let draft): drafts.first { $0.id == draft.id }.map(StudioCard.draft)
        case .submission(let submission): submissions.first { $0.id == submission.id }.map(StudioCard.submission)
        case .story(let story): stories.first { $0.id == story.id }.map(StudioCard.story)
        }
    }

    private mutating func remove(_ card: StudioCard) {
        switch card {
        case .draft(let draft): drafts.removeAll { $0.id == draft.id }
        case .submission(let submission): submissions.removeAll { $0.id == submission.id }
        case .story(let story): stories.removeAll { $0.id == story.id }
        }
        followListedCards()
    }
}
