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
    case close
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
    private let analytics: any AnalyticsTracking
    private let clock: any AppClock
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
            analytics: analytics,
            clock: clock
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
        analytics: any AnalyticsTracking,
        clock: any AppClock
    ) {
        self.draftId = draftId
        self.storylineIndex = storylineIndex
        self.records = records
        self.artStyleSource = artStyles
        self.sessions = sessions
        self.policy = policy
        self.trials = trials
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
        case .close:
            isLeaving = true
            analytics.track(.createExitClicked(stepName: "additionalInfo", stepNumber: 3))
            sessions.leave(draftId: draftId)
            emit(.close)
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
        // 이프 부족 사전 확인은 이프 부족 안내 작업이 이 자리에 더합니다.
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
        case .toggleRecommendation, .addInput, .editInput, .removeInput, .selectArtStyle, .setPublic, .reselect, .close:
            true
        case .appeared, .retryArtStyles, .complete, .confirmReselect, .dismissReselect, .saveDraft, .enteredBackground,
            .resolveDraftConflict:
            false
        }
    }
}
