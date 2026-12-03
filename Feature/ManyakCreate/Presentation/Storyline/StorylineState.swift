import Foundation
import ManyakCommon

/// 스토리라인 단계의 화면 상태입니다.
public struct StorylineState: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        /// 기기 기록이나 서버 초안을 읽는 중입니다. 단계 화면을 그리지 않습니다.
        case restoring
        /// 카드로 연 초안을 읽지 못했습니다. 헤더 아래에 오류와 다시 시도를 둡니다.
        case loadFailed
        case generating
        /// 결과, 또는 결과 없는 실패입니다.
        case loaded
    }

    /// 선택한 키워드 보기 시트입니다.
    public enum KeywordsSheet: Equatable, Sendable {
        case loading
        case loaded([StorylineKeywordGroup])
        case failed
    }

    static let expectedStorylineCount = 3

    public var phase: Phase = .restoring
    public var generation: StorylineGeneration?
    public var activeIndex = 0
    /// 생성이나 다시 만들기가 실패했습니다. 이전 결과가 있으면 그 결과를 그대로 보입니다.
    public var hasGenerationError = false
    public var ratings: [Int64: StorylineRating] = [:]
    /// 지난 지연 힌트 수입니다. 15초에 하나, 30초에 둘입니다.
    public var delayHints = 0
    /// 마지막으로 보낸 요청의 키워드 수입니다. 0보다 크면 선택한 키워드를 보일 수 있습니다.
    public var keywordCount = 0
    public var keywordsSheet: KeywordsSheet?
    public var draftSave = DraftSaveState()
    /// 결과 없이 실패했지만 서버가 받았을 수 있어 생성 중 기록을 남겼습니다. 다시 열면 복구 조회합니다.
    var keepsGenerationRecord = false
    /// 띄운 이탈 확인입니다.
    public var exitPrompt: CreateExitWarning?
    /// 키워드 단계로 돌아가는 중입니다. 떠나는 화면이 바뀌어 보이지 않게 상태를 더 바꾸지 않습니다.
    var isLeaving = false
    /// 카드로 이어서 열어 이 단계를 거쳐 갔습니다. 돌아와도 첫 진입 안내를 열지 않습니다.
    var skipsTutorial = false

    var storylines: [StorylineGeneration.Storyline] { generation?.storylines ?? [] }

    public var activeStoryline: StorylineGeneration.Storyline? {
        storylines.indices.contains(activeIndex) ? storylines[activeIndex] : nil
    }

    /// 순번 탭 수입니다. 결과가 없으면 기대 개수만큼 잠긴 탭을 둡니다.
    public var tabCount: Int { storylines.isEmpty ? Self.expectedStorylineCount : storylines.count }

    public var canSelect: Bool { phase == .loaded && activeStoryline != nil }

    /// 첫 진입 안내를 받을 수 있는 화면입니다. 결과 세 개가 보이고 생성 실패, 키워드 시트, 저장 충돌 확인, 이탈 확인이 없을 때입니다.
    public var tutorialScreen: CreateTutorialStage? {
        let isReady = phase == .loaded && !storylines.isEmpty && !hasGenerationError
        let isBlocked =
            keywordsSheet != nil || draftSave.conflictVersion != nil || exitPrompt != nil || isLeaving || skipsTutorial
        return isReady && !isBlocked ? .storyline : nil
    }
}

/// 선택한 키워드 보기 시트의 묶음 하나입니다. 이름을 모르는 키워드는 빠집니다.
public struct StorylineKeywordGroup: Equatable, Sendable, Identifiable {
    public enum Kind: Equatable, Sendable {
        case genre
        case protagonist
        /// 주변 인물이 하나뿐이면 순번이 `nil`입니다.
        case supporting(number: Int?)
    }

    public let kind: Kind
    public let names: [String]

    public var id: String {
        switch kind {
        case .genre: "genre"
        case .protagonist: "protagonist"
        case .supporting(let number): "supporting-\(number ?? 0)"
        }
    }
}

/// 스토리라인 단계의 Event를 상태에 반영합니다.
enum StorylineReducer {
    static func reduce(_ state: StorylineState, _ event: StorylineEvent) -> StorylineState {
        var state = state
        if state.isLeaving { return state }
        switch event {
        case .generationStarted:
            state.phase = .generating
            state.keepsGenerationRecord = false
            state.hasGenerationError = false
            state.delayHints = 0
        case .keywordCountChanged(let count):
            state.keywordCount = count
        case .delayHintReached(let count):
            if state.phase == .generating { state.delayHints = count }
        case .generated(let generation, let activeIndex):
            state.phase = .loaded
            state.generation = generation
            state.activeIndex = activeIndex
            state.hasGenerationError = false
            state.ratings = [:]
            state.delayHints = 0
            state.keepsGenerationRecord = false
        case .generationFailed(let previous, let activeIndex, let keepsRecord):
            state.keepsGenerationRecord = keepsRecord
            state.phase = .loaded
            state.generation = previous
            state.activeIndex = activeIndex
            state.hasGenerationError = true
            state.delayHints = 0
        case .tabSelected(let index):
            if state.storylines.indices.contains(index) { state.activeIndex = index }
        case .ratingChanged(let id, let rating):
            state.ratings[id] = rating
        case .keywordsSheetChanged(let sheet):
            state.keywordsSheet = sheet
        case .loadFailed:
            state.phase = .loadFailed
        case .restoreRetried:
            state.phase = .restoring
        case .draftSaveChanged(let draftSave):
            state.draftSave = draftSave
        case .exitPromptChanged, .leaving, .tutorialSkipped:
            state = reduceExit(state, event)
        }
        return state
    }

    /// 이탈 확인, 떠남, 첫 진입 안내 건너뛰기입니다.
    private static func reduceExit(_ state: StorylineState, _ event: StorylineEvent) -> StorylineState {
        var state = state
        switch event {
        case .exitPromptChanged(let prompt): state.exitPrompt = prompt
        case .leaving: state.isLeaving = true
        case .tutorialSkipped: state.skipsTutorial = true
        default: break
        }
        return state
    }
}

extension StorylineStore {
    /// 장르, 주인공, 주변 인물 순서의 묶음입니다. 인물 이름과 성별은 넣지 않고 비는 묶음은 뺍니다.
    nonisolated static func keywordGroups(
        _ command: StorylineGenerationCommand,
        names: [Int64: String]
    ) -> [StorylineKeywordGroup] {
        func labels(_ ids: [Int64], _ custom: [String]) -> [String] {
            ids.compactMap { names[$0] } + custom
        }
        var groups: [StorylineKeywordGroup] = []
        let genres = labels(command.genreTagIds, command.customGenreTags)
        if !genres.isEmpty { groups.append(.init(kind: .genre, names: genres)) }
        let protagonist = labels(command.protagonist.featureTagIds, command.protagonist.customTags)
        if !protagonist.isEmpty { groups.append(.init(kind: .protagonist, names: protagonist)) }
        let numbered = command.supportingCharacters.count > 1
        for (index, character) in command.supportingCharacters.enumerated() {
            let features = labels(character.featureTagIds, character.customTags)
            guard !features.isEmpty else { continue }
            groups.append(.init(kind: .supporting(number: numbered ? index + 1 : nil), names: features))
        }
        return groups
    }
}
