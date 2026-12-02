import Foundation

/// 스토리라인 생성 결과입니다. 생성 응답과 기기 기록 `generation` 열이 같은 형식이고 서버 초안에는 넣지 않습니다.
public struct StorylineGeneration: Equatable, Codable, Sendable {
    public struct RecommendedInfo: Equatable, Codable, Sendable, Identifiable {
        public let id: Int64
        public let text: String

        public init(id: Int64, text: String) {
            self.id = id
            self.text = text
        }
    }

    public struct Storyline: Equatable, Codable, Sendable, Identifiable {
        public let id: Int64
        public let storyline: String
        public let recommendedInfos: [RecommendedInfo]

        public init(id: Int64, storyline: String, recommendedInfos: [RecommendedInfo] = []) {
            self.id = id
            self.storyline = storyline
            self.recommendedInfos = recommendedInfos
        }

        public init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            id = try container.decode(Int64.self, forKey: .id)
            storyline = try container.decode(String.self, forKey: .storyline)
            recommendedInfos = (try? container.decodeIfPresent([RecommendedInfo].self, forKey: .recommendedInfos)) ?? []
        }
    }

    public let simpleCreationId: Int64
    public let storylines: [Storyline]

    public init(simpleCreationId: Int64, storylines: [Storyline]) {
        self.simpleCreationId = simpleCreationId
        self.storylines = storylines
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        simpleCreationId = try container.decode(Int64.self, forKey: .simpleCreationId)
        storylines = (try? container.decodeIfPresent([Storyline].self, forKey: .storylines)) ?? []
    }
}

/// 스토리라인 평가입니다. 원시 값은 서버 계약입니다.
public enum StorylineRating: String, Codable, Sendable {
    case good = "GOOD"
    case bad = "BAD"
}

/// 생성 요청 복구 조회의 결과입니다.
public enum CreationRequestStatus: Equatable, Sendable {
    case pending
    case failed
    case storylines(StorylineGeneration)
    /// 스토리 완성 단계의 요청이었습니다. 스토리라인 단계에서는 계약 위반이라 실패로 봅니다.
    case story(id: String, title: String)
}

/// 생성 결과 위의 진행입니다. 기기 기록 `progress` 열의 형식이고 키 이름은 Android `ProgressDto`와 같습니다.
/// 읽을 때 빠진 키는 기본값으로 채웁니다.
struct CreationProgress: Equatable, Codable, Sendable {
    /// 추가 정보 단계로 넘긴 스토리라인의 순번입니다.
    var selectedStorylineIndex: Int?
    /// 보고 있는 순번 탭입니다.
    var activeStorylineIndex = 0
    var additionalInfoInputs: [String] = []
    var selectedRecommendations: [String] = []
    /// 화풍 code입니다.
    var artStyle: String?
    /// `PRIVATE`일 때만 값이 있고 없으면 공개입니다.
    var visibility: String?

    init(
        selectedStorylineIndex: Int? = nil,
        activeStorylineIndex: Int = 0,
        additionalInfoInputs: [String] = [],
        selectedRecommendations: [String] = [],
        artStyle: String? = nil,
        visibility: String? = nil
    ) {
        self.selectedStorylineIndex = selectedStorylineIndex
        self.activeStorylineIndex = activeStorylineIndex
        self.additionalInfoInputs = additionalInfoInputs
        self.selectedRecommendations = selectedRecommendations
        self.artStyle = artStyle
        self.visibility = visibility
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        selectedStorylineIndex = try? container.decodeIfPresent(Int.self, forKey: .selectedStorylineIndex)
        activeStorylineIndex = (try? container.decodeIfPresent(Int.self, forKey: .activeStorylineIndex)) ?? 0
        additionalInfoInputs = (try? container.decodeIfPresent([String].self, forKey: .additionalInfoInputs)) ?? []
        selectedRecommendations =
            (try? container.decodeIfPresent([String].self, forKey: .selectedRecommendations)) ?? []
        artStyle = try? container.decodeIfPresent(String.self, forKey: .artStyle)
        visibility = try? container.decodeIfPresent(String.self, forKey: .visibility)
    }

    /// 보고 있는 순번 탭을 결과의 범위 안으로 맞춥니다. 기록에서 읽은 값이 범위를 벗어날 수 있습니다.
    func clampingActiveIndex(to generation: StorylineGeneration) -> CreationProgress {
        var progress = self
        progress.activeStorylineIndex = min(max(activeStorylineIndex, 0), max(generation.storylines.count - 1, 0))
        return progress
    }

    /// 새 결과를 받으면 선택과 추가 정보를 비우고 화풍과 공개 범위만 남깁니다.
    func forNewStorylines() -> CreationProgress {
        CreationProgress(artStyle: artStyle, visibility: visibility)
    }
}
