import Foundation

/// 스토리라인 생성 요청 하나입니다. 기기 기록 `generationCommand` 열과 서버 초안의 `generationRequest`가 같은 형식이고
/// `POST stories/simple/storylines` 본문의 바탕입니다. 같은 실패 요청을 다시 보낼 때는 `requestId`를 유지합니다.
public struct StorylineGenerationCommand: Equatable, Codable, Sendable {
    public struct Character: Equatable, Codable, Sendable {
        /// 비운 이름은 `nil`이고 서버가 짓습니다.
        public var name: String?
        public var gender: CharacterGender?
        public var featureTagIds: [Int64]
        /// 선택한 직접 입력 키워드 이름입니다.
        public var customTags: [String]

        public init(name: String?, gender: CharacterGender?, featureTagIds: [Int64], customTags: [String]) {
            self.name = name
            self.gender = gender
            self.featureTagIds = featureTagIds
            self.customTags = customTags
        }

        public init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            name = try container.decodeIfPresent(String.self, forKey: .name)
            gender = (try? container.decodeIfPresent(String.self, forKey: .gender)).flatMap(
                CharacterGender.init(rawValue:)
            )
            featureTagIds = (try? container.decodeIfPresent([Int64].self, forKey: .featureTagIds)) ?? []
            customTags = (try? container.decodeIfPresent([String].self, forKey: .customTags)) ?? []
        }

        /// 키워드 입력을 요청 인물로 바꿉니다. 이름은 앞뒤 공백을 빼고 비면 `nil`입니다.
        init(_ keyword: KeywordCharacter) {
            let trimmed = keyword.name.trimmingCharacters(in: .whitespacesAndNewlines)
            self.init(
                name: trimmed.isEmpty ? nil : trimmed,
                gender: keyword.gender,
                featureTagIds: keyword.selectedTagIds,
                customTags: keyword.customTags.filter(\.selected).map(\.name)
            )
        }
    }

    public var requestId: String
    /// 고른 순서입니다.
    public var genreTagIds: [Int64]
    /// 새 요청에는 넣지 않습니다. 이전 요청을 다시 보낼 때만 저장한 값을 그대로 씁니다.
    public var customGenreTags: [String]
    public var protagonist: Character
    public var supportingCharacters: [Character]
    /// 바로 직전 요청의 `requestId`입니다. 처음 생성은 `nil`입니다.
    public var parentCreationId: String?
    public var isRegenerated: Bool

    public init(
        requestId: String,
        genreTagIds: [Int64],
        customGenreTags: [String] = [],
        protagonist: Character,
        supportingCharacters: [Character],
        parentCreationId: String? = nil,
        isRegenerated: Bool = false
    ) {
        self.requestId = requestId
        self.genreTagIds = genreTagIds
        self.customGenreTags = customGenreTags
        self.protagonist = protagonist
        self.supportingCharacters = supportingCharacters
        self.parentCreationId = parentCreationId
        self.isRegenerated = isRegenerated
    }

    /// 키워드 입력으로 새 생성 요청을 만듭니다. 비운 주변 인물도 넣어 서버가 채우게 합니다.
    init(requestId: String, keywords: KeywordDraftSnapshot) {
        self.init(
            requestId: requestId,
            genreTagIds: keywords.selectedGenreTagIds,
            protagonist: Character(keywords.protagonist),
            supportingCharacters: keywords.supportingCharacters.map(Character.init)
        )
    }
}
