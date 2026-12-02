import Foundation
import ManyakAnalytics
import ManyakCommon

public enum AdditionalInfoIntent: Sendable {
    case appeared
    case toggleRecommendation(String)
    case addInput
    case editInput(id: Int, text: String)
    case removeInput(id: Int)
    case retryArtStyles
    case selectArtStyle(String)
    case setPublic(Bool)
    case complete
    case reselect
    case confirmReselect
    case dismissReselect
    case saveDraft
    /// 앱이 백그라운드로 갔습니다. 바뀐 입력이 있으면 알리지 않고 저장합니다.
    case enteredBackground
    /// 저장 충돌 확인의 선택입니다. `true`면 지금 입력으로 덮어씁니다.
    case resolveDraftConflict(overwrite: Bool)
    /// 헤더 닫기입니다. 이 단계는 결과가 늘 남아 확인을 띄웁니다.
    case close
    case confirmClose
    case dismissClose
    case shortage(CreditShortageIntent)
    /// 외부 진입이 이 화면 위의 이프 부족 시트를 닫습니다. 입력은 그대로 둡니다.
    case dismissForExternalEntry
}

public enum AdditionalInfoEffect: Equatable, Sendable {
    /// 추가 정보 라우트를 걷고 아래의 스토리라인 단계로 돌아갑니다. 고른 스토리라인을 찾지 못했을 때도 씁니다.
    case returnToStoryline
    /// 완성 요청을 기기에 남기고 보냈습니다. 결과는 제작 탭이 보입니다.
    case complete(draftId: String)
    /// 완성 요청을 기기에 남기지 못해 보내지 않았습니다. 입력은 그대로입니다.
    case completionFailed
    case draftNotice(DraftSaveNotice)
    case close
    /// 초안을 남기고 퍼널을 떠났습니다. 제작 탭 루트 위에 이프 충전을 엽니다.
    case openCreditCharge
    case attendance(AttendanceOutcome)
}

/// 스토리 완성 비용입니다. 체험이 남았으면 정가에 취소선을 긋고 0을 보입니다.
public struct StoryCompletionCost: Equatable, Sendable {
    public let price: Int
    public let isFree: Bool
}

/// 간편 제작 추가 정보 단계의 Store입니다. 추천과 자유 입력, 화풍과 공개 범위를 받습니다.
///
/// 입력은 바뀔 때마다 간편 제작 세션의 진행에 옮겨 적어 스토리라인 단계와 완성 요청이 같은 값을 읽습니다.
/// 기기 기록이나 서버 초안에는 임시 저장과 백그라운드 저장이 씁니다. 세션이 비어 있으면(앱을 다시 열어 이어 가면)
/// 기기 기록에서 채웁니다.
@MainActor
public final class AdditionalInfoStore: MviStore<
    AdditionalInfoIntent, AdditionalInfoEvent, AdditionalInfoState, AdditionalInfoEffect
>
{
    private enum Work: Hashable {
        case restore
        case artStyles
        case draftSave(Int)
        case draftSaveLock
    }

    private let draftId: String
    private let storylineIndex: Int
    private let records: any AdditionalInfoRecords
    private let artStyleSource: any ArtStyleCatalogSource
    private let sessions: SimpleCreationSessions
    private let policy: any CreditPolicyAccess
    private let trials: any TrialsAccess
    private let members: any MemberCreditAccess
    private let shortageController: CreditShortageController<AdditionalInfoEvent, AdditionalInfoEffect>
    private let analytics: any AnalyticsTracking
    private let clock: any AppClock
    /// 첫 진입 안내입니다. 추가 정보 단계를 이 화면에서 엽니다.
    public let tutorial: CreateTutorialController
    private var hasAppeared = false
    private var saveCount = 0
    /// 스토리라인 단계로 돌아가거나 닫는 중입니다. 떠나며 비운 진행을 다시 쓰지 않습니다.
    private var isLeaving = false

    public convenience init(
        draftId: String,
        storylineIndex: Int,
        progress: CreationProgressRepository,
        artStyles: any ArtStyleCatalogSource,
        sessions: SimpleCreationSessions,
        policy: any CreditPolicyAccess,
        trials: any TrialsAccess,
        members: any MemberCreditAccess,
        attendance: any AttendanceClaimer,
        tutorial: any CreateTutorialProgress,
        analytics: any AnalyticsTracking,
        clock: any AppClock
    ) {
        self.init(
            draftId: draftId,
            storylineIndex: storylineIndex,
            records: progress,
            artStyles: artStyles,
            sessions: sessions,
            policy: policy,
            trials: trials,
            members: members,
            attendance: attendance,
            analytics: analytics,
            clock: clock,
            tutorial: tutorial
        )
    }

    init(
        draftId: String,
        storylineIndex: Int,
        records: any AdditionalInfoRecords,
        artStyles: any ArtStyleCatalogSource,
        sessions: SimpleCreationSessions,
        policy: any CreditPolicyAccess,
        trials: any TrialsAccess,
        members: any MemberCreditAccess,
        attendance: any AttendanceClaimer,
        analytics: any AnalyticsTracking,
        clock: any AppClock,
        tutorial: (any CreateTutorialProgress)? = nil
    ) {
        self.tutorial = CreateTutorialController(progress: tutorial, clock: clock, analytics: analytics)
        self.draftId = draftId
        self.storylineIndex = storylineIndex
        self.records = records
        self.artStyleSource = artStyles
        self.sessions = sessions
        self.policy = policy
        self.trials = trials
        self.members = members
        shortageController = CreditShortageController(
            attendance: attendance,
            members: members,
            event: { .shortage($0) },
            effect: { .attendance($0) }
        )
        self.analytics = analytics
        self.clock = clock
        super.init(initialState: AdditionalInfoState())
        sessions.open(draftId: draftId)
    }

    /// 정가를 아직 받지 못했으면 `nil`입니다. 체험 사용량을 모르면 정가를 보입니다.
    public var completionCost: StoryCompletionCost? {
        policy.policy.map {
            StoryCompletionCost(price: $0.storyCreationCost, isFree: trials.trials?.storyCreation.isFree ?? false)
        }
    }

    private var result: StorylineSessionResult? {
        get { sessions.storylines(draftId: draftId) }
        set { sessions.updateStorylines(newValue, draftId: draftId) }
    }

    public override func handle(_ intent: AdditionalInfoIntent) async {
        // 완성 요청을 남기는 동안 바꾼 입력은 요청 행에 담기지 않으니 받지 않습니다. 닫기도 그 요청의 결과를 기다립니다.
        if isLeaving, intent.editsOrLeaves { return }
        switch intent {
        case .appeared:
            appeared()
        case .toggleRecommendation, .addInput, .editInput, .removeInput:
            await editInputs(intent)
        case .retryArtStyles:
            loadArtStyles()
        case .selectArtStyle(let code):
            await change(.artStyleSelected(code))
        case .setPublic(let isPublic):
            await change(.visibilityChanged(isPublic: isPublic))
        case .complete:
            await complete()
        case .reselect:
            await reselect()
        case .confirmReselect:
            dispatch(.reselectConfirmationChanged(false))
            returnToStoryline()
        case .dismissReselect:
            dispatch(.reselectConfirmationChanged(false))
        case .saveDraft, .enteredBackground, .resolveDraftConflict:
            await handleDraft(intent)
        case .close, .confirmClose, .dismissClose:
            handleClose(intent)
        case .shortage(let intent):
            await handleShortage(intent)
        case .dismissForExternalEntry:
            // 앞 Intent를 기다리는 사이 충전 이동이 끝나면 방금 연 목적지를 걷어 내므로 바로 취소합니다.
            shortageController.handle(.dismissForExternalEntry, state: state.shortage, store: self) {
                _ throws(CancellationError) in false
            }
        }
    }

    private func handleDraft(_ intent: AdditionalInfoIntent) async {
        switch intent {
        case .saveDraft:
            await awaitDispatchedEvents()
            guard canSaveDraft else { return }
            saveDraft(notify: true)
        case .enteredBackground:
            guard !isLeaving else { return }
            saveDraft(notify: false)
        case .resolveDraftConflict(let overwrite):
            await awaitDispatchedEvents()
            guard let version = state.draftSave.conflictVersion else { return }
            dispatch(.draftSaveChanged(DraftSaveState()))
            if overwrite { saveDraft(notify: true, overwriting: version) }
        default:
            break
        }
    }

    public override nonisolated static func reduce(
        _ state: AdditionalInfoState,
        _ event: AdditionalInfoEvent
    ) -> AdditionalInfoState {
        AdditionalInfoReducer.reduce(state, event)
    }

    // MARK: 진입

    private func appeared() {
        guard !hasAppeared else { return }
        hasAppeared = true
        analytics.track(.createStepViewed(name: "additionalInfo", number: 3))
        loadArtStyles()
        if let kept = result {
            show(kept)
            return
        }
        launch(Work.restore) { [weak self] output throws(CancellationError) in
            await self?.restore(output: output)
        }
    }

    /// 세션이 비었으면 기기 기록의 결과로 채웁니다. 결과가 없으면 스토리라인 단계가 기록을 다시 판정합니다.
    private func restore(output: MviOutput<AdditionalInfoEvent, AdditionalInfoEffect>) async {
        if case .result(let generation, let command, let progress, let completion, let version) =
            await records.storylineRecord(draftId: draftId), result == nil
        {
            sessions.serverDraftVersion = version
            result = StorylineSessionResult(
                generation: generation,
                command: command,
                progress: progress.clampingActiveIndex(to: generation),
                completion: completion
            )
            sessions.markStorylinesSaved(draftId: draftId)
        }
        guard let kept = result else {
            output.emit(.returnToStoryline)
            return
        }
        show(kept)
    }

    private func show(_ kept: StorylineSessionResult) {
        guard kept.generation.storylines.indices.contains(storylineIndex) else {
            emit(.returnToStoryline)
            return
        }
        let restore = AdditionalInfoRestore(
            generation: kept.generation,
            storylineIndex: storylineIndex,
            progress: kept.progress
        )
        result?.progress.selectedStorylineIndex = storylineIndex
        result?.progress.selectedRecommendations = restore.selectedRecommendations
        dispatch(.restored(restore))
    }

    private func loadArtStyles() {
        let source = artStyleSource
        launch(Work.artStyles) { output throws(CancellationError) in
            await output.send(.artStylesChanged(.loading))
            switch try await source.artStyles() {
            case .success(let styles): await output.send(.artStylesChanged(.loaded(styles)))
            case .failure: await output.send(.artStylesChanged(.failed))
            }
        }
    }

    // MARK: 입력

    private func editInputs(_ intent: AdditionalInfoIntent) async {
        await awaitDispatchedEvents()
        switch intent {
        case .toggleRecommendation(let text):
            analytics.track(.recommendedInfoClicked(selected: !state.selectedRecommendations.contains(text)))
            await change(.recommendationToggled(text))
        case .addInput:
            guard state.canAddInput else { return }
            analytics.track(.additionalInfoAddClicked)
            await change(.inputAdded)
        case .editInput(let id, let text):
            await change(.inputEdited(id: id, text: text))
        case .removeInput(let id):
            guard state.inputs.contains(where: { $0.id == id }) else { return }
            analytics.track(.additionalInfoRemoveClicked)
            await change(.inputRemoved(id: id))
        default:
            break
        }
    }

    private func reselect() async {
        await awaitDispatchedEvents()
        guard state.phase == .loaded else { return }
        if state.hasAdditionalInfo {
            dispatch(.reselectConfirmationChanged(true))
        } else {
            returnToStoryline()
        }
    }

    /// 상태를 바꾸고 세션의 진행에 옮겨 적습니다.
    private func change(_ event: AdditionalInfoEvent) async {
        dispatch(event)
        await awaitDispatchedEvents()
        guard state.phase == .loaded, !isLeaving else { return }
        result?.progress.additionalInfoInputs = state.inputs.map(\.text)
        result?.progress.selectedRecommendations = state.selectedRecommendations
        result?.progress.artStyle = state.artStyle
        result?.progress.visibility = state.visibilityValue
    }

    /// 앞에 선 임시 저장이 끝난 뒤 완성 요청을 기기에 남기고 보냅니다. 남기지 못하면 보내지 않고 입력을 그대로 둡니다.
    ///
    /// 명령은 세션 결과에 먼저 적어, 남기지 못해 다시 누르거나 나중에 이어 와도 같은 입력이면 같은 요청이 됩니다.
    private func complete() async {
        await awaitDispatchedEvents()
        guard state.phase == .loaded, !isLeaving else { return }
        guard state.artStyle != nil else {
            dispatch(.artStyleRequired)
            return
        }
        guard var submitted = result, submitted.generation.storylines.indices.contains(storylineIndex) else { return }
        // 서버도 402로 막지만 그 응답은 제작 탭으로 떠난 뒤에 와서 퍼널 안에서 알릴 수 없습니다.
        if isKnownCreditShort {
            await handleShortage(.open)
            return
        }
        let command = StoryCompletionCommand(
            reusing: submitted.completion,
            simpleCreationId: submitted.generation.simpleCreationId,
            storylineId: submitted.generation.storylines[storylineIndex].id,
            additionalInfos: state.completionInfos,
            artStyle: state.artStyle,
            visibility: state.isPublic
                ? StoryCompletionCommand.publicVisibility : StoryCompletionCommand.privateVisibility,
            draftId: draftId
        )
        submitted.completion = command
        result = submitted
        isLeaving = true
        dispatch(.submittingChanged(true))
        analytics.track(.storyCompletionRequested(creationId: command.simpleCreationId))
        let (records, submission) = (records, submitted)
        let submittedNow = await sessions.submitCompletion(draftId: draftId) { version in
            await records.submitCompletion(submission, command: command, serverDraftVersion: version)
        }
        if submittedNow {
            emit(.complete(draftId: draftId))
        } else {
            isLeaving = false
            dispatch(.submittingChanged(false))
            analytics.track(.completeErrorShown(stage: "story"))
            emit(.completionFailed)
        }
    }

    // MARK: 이프 부족

    /// 체험이 남지 않았고 아는 잔액이 정가에 못 미치는지입니다. 잔액, 정가, 체험 사용량 가운데 하나라도 모르면 막지 않고
    /// 서버가 판정합니다.
    private var isKnownCreditShort: Bool {
        guard let price = policy.policy?.storyCreationCost, let trial = trials.trials?.storyCreation else {
            return false
        }
        return CreditPrecheck.blocks(balance: members.memberCredit?.balance, appliedCost: trial.isFree ? 0 : price)
    }

    private func handleShortage(_ intent: CreditShortageIntent) async {
        await awaitDispatchedEvents()
        let isIdle = state.shortage.sheet?.isBusy == false
        switch intent {
        case .open where !state.shortage.isPresented: analytics.track(.createShortageShown)
        case .charge where isIdle: analytics.track(.createShortageChargeClicked)
        case .claimAttendance where isIdle: analytics.track(.createShortageAttendanceClicked)
        default: break
        }
        shortageController.handle(intent, state: state.shortage, store: self) {
            [weak self] output throws(CancellationError) in
            try await self?.leaveForCharge(output: output) ?? false
        }
    }

    /// 임시 저장 버튼과 같은 저장을 기다려 남았을 때만 퍼널을 떠납니다. 떠나면 편집 상태는 버리고 남긴 초안만
    /// 제작 탭의 초안 카드로 이어 갑니다. 실패와 충돌은 버튼 저장처럼 알리고 퍼널에 남습니다. 충돌 확인을 띄우려고
    /// 시트를 닫는 일은 reduce가 합니다.
    private func leaveForCharge(
        output: MviOutput<AdditionalInfoEvent, AdditionalInfoEffect>
    ) async throws(CancellationError) -> Bool {
        guard state.phase == .loaded, !isLeaving else { return false }
        let hasChanges = sessions.hasUnsavedStorylines(draftId: draftId)
        let saved = await sessions.saveStorylines(draftId: draftId, storage: records)
        // 저장은 취소돼도 끝까지 갑니다. 외부 진입이 이동을 취소했으면 남은 초안만 두고 퍼널에 머뭅니다.
        if Task.isCancelled { throw CancellationError() }
        switch saved {
        case .saved:
            if hasChanges { analytics.track(.createDraftSaved(step: "additional-info")) }
            isLeaving = true
            sessions.leave(draftId: draftId)
            await output.emit(.openCreditCharge)
            return true
        case .conflict(let version):
            await output.send(.draftSaveChanged(DraftSaveState(conflictVersion: version)))
            return false
        case .failed(let failure):
            await output.emit(.draftNotice(.failed(failure)))
            return false
        case nil:
            return false
        }
    }

    /// 닫기가 띄울 확인입니다. 고른 스토리라인의 결과가 남아 제작 탭에서 이어 가므로 늘 확인합니다.
    public var exitWarning: CreateExitWarning {
        sessions.hasUnsavedStorylineContent(draftId: draftId) ? .unsavedChanges : .savedDraft
    }

    private func handleClose(_ intent: AdditionalInfoIntent) {
        switch intent {
        case .close:
            dispatch(.exitPromptChanged(exitWarning))
        case .confirmClose:
            dispatch(.exitPromptChanged(nil))
            isLeaving = true
            analytics.track(.createExitClicked(stepName: "additionalInfo", stepNumber: 3))
            sessions.leave(draftId: draftId)
            emit(.close)
        default:
            dispatch(.exitPromptChanged(nil))
        }
    }

    // MARK: 임시 저장

    /// 입력을 보이는 동안 마지막으로 남긴 뒤 바뀐 진행이 있고 잠겨 있지 않으면 누를 수 있습니다.
    public var canSaveDraft: Bool {
        state.phase == .loaded && !isLeaving && state.draftSave.status == .idle
            && state.draftSave.conflictVersion == nil && sessions.hasUnsavedStorylines(draftId: draftId)
    }

    /// 사용자가 누른 저장만 버튼을 잠그고 결과를 알립니다. 백그라운드 저장은 실패와 충돌도 알리지 않습니다.
    private func saveDraft(notify: Bool, overwriting: Int64? = nil) {
        if notify { dispatch(.draftSaveChanged(DraftSaveState(status: .saving))) }
        saveCount += 1
        let (sessions, records, draftId, clock, analytics) = (sessions, records, draftId, clock, analytics)
        launch(Work.draftSave(saveCount)) { [weak self] output throws(CancellationError) in
            let result = await sessions.saveStorylines(draftId: draftId, storage: records, overwriting: overwriting)
            if case .saved = result { analytics.track(.createDraftSaved(step: "additional-info")) }
            guard notify else { return }
            let (next, notice) = DraftSaveState.after(result)
            await output.send(.draftSaveChanged(next))
            if let notice { await output.emit(.draftNotice(notice)) }
            guard next.status == .saved else { return }
            _ = await self?.launch(Work.draftSaveLock, policy: .restart) { output throws(CancellationError) in
                try await clock.sleep(for: DraftSaveState.lockDuration)
                await output.send(.draftSaveChanged(DraftSaveState()))
            }
        }
    }

    /// 고른 스토리라인과 추가 정보, 추천 선택을 지우고 돌아갑니다. 화풍과 공개 범위는 남깁니다.
    private func returnToStoryline() {
        guard !isLeaving else { return }
        isLeaving = true
        analytics.track(.backToStorylineClicked)
        result?.progress.selectedStorylineIndex = nil
        result?.progress.additionalInfoInputs = []
        result?.progress.selectedRecommendations = []
        emit(.returnToStoryline)
    }
}

extension AdditionalInfoIntent {
    fileprivate var editsOrLeaves: Bool {
        switch self {
        case .toggleRecommendation, .addInput, .editInput, .removeInput, .selectArtStyle, .setPublic, .reselect, .close,
            .confirmClose:
            true
        case .appeared, .retryArtStyles, .complete, .confirmReselect, .dismissReselect, .saveDraft, .enteredBackground,
            .resolveDraftConflict, .dismissClose, .shortage, .dismissForExternalEntry:
            false
        }
    }
}
