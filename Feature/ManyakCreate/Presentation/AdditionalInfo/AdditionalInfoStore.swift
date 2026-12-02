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
    case close
}

public enum AdditionalInfoEffect: Equatable, Sendable {
    /// 추가 정보 라우트를 걷고 아래의 스토리라인 단계로 돌아갑니다. 고른 스토리라인을 찾지 못했을 때도 씁니다.
    case returnToStoryline
    /// 입력을 마치고 완성을 눌렀습니다. 입력은 간편 제작 세션의 진행에 있습니다.
    case complete(draftId: String)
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
/// 기기 기록에 쓰는 것은 초안 저장의 몫입니다. 세션이 비어 있으면(앱을 다시 열어 이어 가면) 기기 기록에서 채웁니다.
@MainActor
public final class AdditionalInfoStore: MviStore<
    AdditionalInfoIntent, AdditionalInfoEvent, AdditionalInfoState, AdditionalInfoEffect
>
{
    private enum Work: Hashable {
        case restore
        case artStyles
    }

    private let draftId: String
    private let storylineIndex: Int
    private let records: any StorylineRecords
    private let artStyleSource: any ArtStyleCatalogSource
    private let sessions: SimpleCreationSessions
    private let policy: any CreditPolicyAccess
    private let trials: any TrialsAccess
    private let analytics: any AnalyticsTracking
    private var hasAppeared = false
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
        analytics: any AnalyticsTracking
    ) {
        self.init(
            draftId: draftId,
            storylineIndex: storylineIndex,
            records: progress,
            artStyles: artStyles,
            sessions: sessions,
            policy: policy,
            trials: trials,
            analytics: analytics
        )
    }

    init(
        draftId: String,
        storylineIndex: Int,
        records: any StorylineRecords,
        artStyles: any ArtStyleCatalogSource,
        sessions: SimpleCreationSessions,
        policy: any CreditPolicyAccess,
        trials: any TrialsAccess,
        analytics: any AnalyticsTracking
    ) {
        self.draftId = draftId
        self.storylineIndex = storylineIndex
        self.records = records
        self.artStyleSource = artStyles
        self.sessions = sessions
        self.policy = policy
        self.trials = trials
        self.analytics = analytics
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
        case .close:
            isLeaving = true
            analytics.track(.createExitClicked(stepName: "additionalInfo", stepNumber: 3))
            sessions.leave(draftId: draftId)
            emit(.close)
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
        if case .result(let generation, let command, let progress, let version) = await records.storylineRecord(
            draftId: draftId
        ), result == nil {
            sessions.serverDraftVersion = version
            result = StorylineSessionResult(
                generation: generation,
                command: command,
                progress: progress.clampingActiveIndex(to: generation)
            )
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

    private func complete() async {
        await awaitDispatchedEvents()
        guard state.phase == .loaded, !isLeaving else { return }
        guard state.artStyle != nil else {
            dispatch(.artStyleRequired)
            return
        }
        emit(.complete(draftId: draftId))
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
