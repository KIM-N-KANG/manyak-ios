import Foundation
import ManyakCommon

/// 추가 정보 단계의 화면 상태입니다.
public struct AdditionalInfoState: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        /// 기기 기록을 읽는 중입니다. 단계 화면을 그리지 않습니다.
        case restoring
        case loaded
    }

    public enum ArtStyles: Equatable, Sendable {
        case loading
        case loaded([ArtStyle])
        case failed
    }

    /// 자유 입력 한 행입니다. 행을 지워도 다른 행의 입력 상태가 섞이지 않게 순번 대신 ID로 구분합니다.
    public struct Input: Equatable, Sendable, Identifiable {
        public let id: Int
        public var text: String
    }

    static let maxInputCount = 10
    static let maxInputLength = 100

    public var phase: Phase = .restoring
    public var storyline = ""
    /// 고른 스토리라인의 추천입니다. 서버 순서입니다.
    public var recommendations: [String] = []
    /// 고른 추천입니다. 고른 순서대로 완성 요청에 실립니다.
    public var selectedRecommendations: [String] = []
    public var inputs: [Input] = []
    var nextInputId = 0
    public var artStyles: ArtStyles = .loading
    /// 고른 화풍 code입니다.
    public var artStyle: String?
    public var isPublic = true
    /// 화풍을 고르지 않고 완성을 눌렀습니다. 화풍을 고르면 내립니다.
    public var showsArtStyleRequired = false
    public var isReselectConfirmationPresented = false
    /// 띄운 이탈 확인입니다.
    public var exitPrompt: CreateExitWarning?
    public var draftSave = DraftSaveState()
    /// 완성 요청을 기기에 남기는 중입니다.
    public var isSubmitting = false
    public var shortage = CreditShortageState()

    public var canAddInput: Bool { inputs.count < Self.maxInputCount }

    /// 다시 고르면 사라질 입력이 있는지입니다. 공백뿐인 행은 입력으로 보지 않습니다.
    public var hasAdditionalInfo: Bool {
        !selectedRecommendations.isEmpty
            || inputs.contains { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    /// 완성 요청에 싣는 추가 정보입니다. 고른 추천을 고른 순서대로, 그 뒤에 비어 있지 않은 자유 입력을 입력 순서대로 둡니다.
    var completionInfos: [String] {
        selectedRecommendations
            + inputs.map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    /// 진행 기록에 남기는 공개 범위 값입니다. 공개면 키를 빼고 비공개만 적습니다.
    var visibilityValue: String? { isPublic ? nil : Self.privateVisibility }

    static let privateVisibility = "PRIVATE"

    /// 첫 진입 안내를 받을 수 있는 화면입니다. 복구를 마쳤고 완성 요청, 다시 고르기 확인, 이프 부족 시트, 저장 충돌 확인,
    /// 이탈 확인이 없을 때입니다.
    public var tutorialScreen: CreateTutorialStage? {
        let isBlocked =
            isSubmitting || isReselectConfirmationPresented || shortage.isPresented || draftSave.conflictVersion != nil
            || exitPrompt != nil
        return phase == .loaded && !isBlocked ? .additionalInfo : nil
    }
}

/// 세션이나 기기 기록에서 읽은 단계 입력입니다.
public struct AdditionalInfoRestore: Equatable, Sendable {
    let storyline: String
    let recommendations: [String]
    let selectedRecommendations: [String]
    let inputs: [String]
    let artStyle: String?
    let isPublic: Bool

    /// 고른 추천은 어느 스토리라인에도 없는 문구를 버립니다. 공개 범위는 비공개 값만 기록에 남습니다.
    init(generation: StorylineGeneration, storylineIndex: Int, progress: CreationProgress) {
        let storyline = generation.storylines[storylineIndex]
        let known = Set(generation.storylines.flatMap { $0.recommendedInfos.map(\.text) })
        self.storyline = storyline.storyline
        recommendations = storyline.recommendedInfos.map(\.text)
        selectedRecommendations = progress.selectedRecommendations.filter(known.contains)
        inputs = progress.additionalInfoInputs
        artStyle = progress.artStyle
        isPublic = progress.visibility != AdditionalInfoState.privateVisibility
    }
}

public enum AdditionalInfoEvent: Sendable {
    case restored(AdditionalInfoRestore)
    case artStylesChanged(AdditionalInfoState.ArtStyles)
    case recommendationToggled(String)
    case inputAdded
    case inputEdited(id: Int, text: String)
    case inputRemoved(id: Int)
    case artStyleSelected(String)
    case visibilityChanged(isPublic: Bool)
    case artStyleRequired
    case reselectConfirmationChanged(Bool)
    case exitPromptChanged(CreateExitWarning?)
    case draftSaveChanged(DraftSaveState)
    case submittingChanged(Bool)
    case shortage(CreditShortageEvent)
}

enum AdditionalInfoReducer {
    static func reduce(_ state: AdditionalInfoState, _ event: AdditionalInfoEvent) -> AdditionalInfoState {
        var state = state
        switch event {
        case .restored(let restore):
            state.phase = .loaded
            state.storyline = restore.storyline
            state.recommendations = restore.recommendations
            state.selectedRecommendations = restore.selectedRecommendations
            // 저장된 입력이 없으면 빈 행 하나로 시작합니다.
            let texts = restore.inputs.isEmpty ? [""] : restore.inputs
            state.inputs = texts.prefix(AdditionalInfoState.maxInputCount).enumerated().map { index, text in
                AdditionalInfoState.Input(id: index, text: String(text.prefix(AdditionalInfoState.maxInputLength)))
            }
            state.nextInputId = state.inputs.count
            state.artStyle = restore.artStyle
            state.isPublic = restore.isPublic
        case .artStylesChanged(let artStyles):
            state.artStyles = artStyles
        case .recommendationToggled, .inputAdded, .inputEdited, .inputRemoved:
            state = reduceInputs(state, event)
        case .artStyleSelected(let code):
            state.artStyle = code
            state.showsArtStyleRequired = false
        case .visibilityChanged(let isPublic):
            state.isPublic = isPublic
        case .artStyleRequired:
            state.showsArtStyleRequired = true
        case .reselectConfirmationChanged(let isPresented):
            state.isReselectConfirmationPresented = isPresented
        case .exitPromptChanged(let prompt):
            state.exitPrompt = prompt
        case .draftSaveChanged(let draftSave):
            state.draftSave = draftSave
        case .submittingChanged(let isSubmitting):
            state.isSubmitting = isSubmitting
        case .shortage(let event):
            state.shortage = state.shortage.reduced(event)
            // 충돌 확인은 퍼널 화면의 알림창이라 시트 위에 뜨지 못합니다. 충전 이동이 충돌로 끝나면 시트를 닫고 확인을 엽니다.
            if event == .chargeFinished(left: false), state.draftSave.conflictVersion != nil {
                state.shortage = state.shortage.reduced(.closed)
            }
        }
        return state
    }

    /// 추천 선택과 자유 입력 행의 변경입니다.
    private static func reduceInputs(_ state: AdditionalInfoState, _ event: AdditionalInfoEvent) -> AdditionalInfoState
    {
        var state = state
        switch event {
        case .recommendationToggled(let text):
            if let index = state.selectedRecommendations.firstIndex(of: text) {
                state.selectedRecommendations.remove(at: index)
            } else if state.recommendations.contains(text) {
                state.selectedRecommendations.append(text)
            }
        case .inputAdded:
            guard state.canAddInput else { break }
            state.inputs.append(.init(id: state.nextInputId, text: ""))
            state.nextInputId += 1
        case .inputEdited(let id, let text):
            guard let index = state.inputs.firstIndex(where: { $0.id == id }) else { break }
            state.inputs[index].text = String(text.prefix(AdditionalInfoState.maxInputLength))
        case .inputRemoved(let id):
            state.inputs.removeAll { $0.id == id }
        default:
            break
        }
        return state
    }
}
