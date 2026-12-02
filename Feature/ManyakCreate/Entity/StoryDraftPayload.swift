import Foundation

/// 서버 초안 STORY_DRAFT payload v1입니다. 키 이름과 값은 Android, 웹과 같습니다.
///
/// 생성 결과 원문은 넣지 않고 초안 상세의 `generation`으로 받습니다. 고른 스토리라인은 순번이 아니라 서버 ID로 씁니다.
struct StoryDraftPayload: Equatable, Codable, Sendable {
    enum Step: String, Codable, Sendable {
        case storylineSelect = "storyline-select"
        case additionalInfo = "additional-info"
    }

    var step: Step
    /// 보여 주는 결과를 만든 요청 전체입니다. 다시 만들기와 선택한 키워드 보기가 씁니다.
    var generationRequest: StorylineGenerationCommand
    var activeStorylineIndex = 0
    var selectedStorylineId: Int64?
    var additionalInfos: [String] = []
    var selectedRecommendations: [String] = []
    var artStyle: String?
    /// `PUBLIC` 또는 `PRIVATE`입니다. 없으면 공개로 엽니다.
    var visibility = "PUBLIC"

    private enum CodingKeys: String, CodingKey {
        case step, generationRequest, activeStorylineIndex, selectedStorylineId, additionalInfos
        case selectedRecommendations, artStyle, visibility, createdStoryId, completionRequest
    }

    /// 생성 결과 위의 진행을 payload로 옮깁니다.
    init(generation: StorylineGeneration, command: StorylineGenerationCommand, progress: CreationProgress) {
        let storylines = generation.storylines
        let selected = progress.selectedStorylineIndex.flatMap {
            storylines.indices.contains($0) ? storylines[$0] : nil
        }
        step = selected == nil ? .storylineSelect : .additionalInfo
        generationRequest = command
        activeStorylineIndex = progress.activeStorylineIndex
        selectedStorylineId = selected?.id
        additionalInfos = progress.additionalInfoInputs
        selectedRecommendations = progress.selectedRecommendations
        artStyle = progress.artStyle
        visibility = progress.visibility == "PRIVATE" ? "PRIVATE" : "PUBLIC"
    }

    /// 고른 스토리라인 본문입니다. 제작 탭 카드의 한 줄 소개로 씁니다.
    func selectedStoryline(in generation: StorylineGeneration) -> String? {
        guard step == .additionalInfo, let id = selectedStorylineId else { return nil }
        return generation.storylines.first { $0.id == id }?.storyline
    }

    /// 요청과 단계를 읽지 못하면 실패하고, 나머지 빠졌거나 형식이 다른 필드는 기본값으로 읽습니다.
    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        step = try container.decode(Step.self, forKey: .step)
        generationRequest = try container.decode(StorylineGenerationCommand.self, forKey: .generationRequest)
        activeStorylineIndex = (try? container.decodeIfPresent(Int.self, forKey: .activeStorylineIndex)) ?? 0
        selectedStorylineId = try? container.decodeIfPresent(Int64.self, forKey: .selectedStorylineId)
        additionalInfos = (try? container.decodeIfPresent([String].self, forKey: .additionalInfos)) ?? []
        selectedRecommendations =
            (try? container.decodeIfPresent([String].self, forKey: .selectedRecommendations)) ?? []
        artStyle = try? container.decodeIfPresent(String.self, forKey: .artStyle)
        visibility = (try? container.decodeIfPresent(String.self, forKey: .visibility)) ?? "PUBLIC"
    }

    /// 없는 값도 `null`로 써서 다른 플랫폼이 같은 모양으로 읽게 합니다. 완성 요청 필드는 완성 단계가 채웁니다.
    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(step, forKey: .step)
        try container.encode(generationRequest, forKey: .generationRequest)
        try container.encode(activeStorylineIndex, forKey: .activeStorylineIndex)
        try container.encode(selectedStorylineId, forKey: .selectedStorylineId)
        try container.encode(additionalInfos, forKey: .additionalInfos)
        try container.encode(selectedRecommendations, forKey: .selectedRecommendations)
        try container.encode(artStyle, forKey: .artStyle)
        try container.encode(visibility, forKey: .visibility)
        try container.encodeNil(forKey: .createdStoryId)
        try container.encodeNil(forKey: .completionRequest)
    }

    /// 상세의 생성 결과 위에 진행을 되돌립니다. 고른 ID를 결과에서 찾지 못하면 스토리라인 선택 단계로 엽니다.
    func progress(in generation: StorylineGeneration) -> CreationProgress {
        let selected =
            step == .additionalInfo
            ? selectedStorylineId.flatMap { id in generation.storylines.firstIndex { $0.id == id } } : nil
        return CreationProgress(
            selectedStorylineIndex: selected,
            activeStorylineIndex: activeStorylineIndex,
            additionalInfoInputs: selected == nil ? [] : additionalInfos,
            selectedRecommendations: selected == nil ? [] : selectedRecommendations,
            artStyle: artStyle,
            visibility: visibility == "PRIVATE" ? "PRIVATE" : nil
        )
        .clampingActiveIndex(to: generation)
    }
}
