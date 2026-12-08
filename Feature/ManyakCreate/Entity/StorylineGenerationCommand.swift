import Foundation

/// 스토리라인 생성 요청 하나입니다. 기기 기록 `generationCommand` 열과 서버 초안의 `generationRequest`가 같은 형식이고
/// `POST stories/simple/storylines` 본문의 바탕입니다. 같은 실패 요청을 다시 보낼 때는 `requestId`를 유지합니다.
public struct StorylineGenerationCommand: Equatable, Codable, Sendable {
    /// 고른 장르, 인물 특징과 직접 입력 키워드를 모두 더한 수입니다.
    public var keywordCount: Int {
        let characters = [protagonist] + supportingCharacters
        return genreTagIds.count + customGenreTags.count
            + characters.reduce(0) { $0 + $1.featureTagIds.count + $1.customTags.count }
    }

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

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        requestId = try container.decode(String.self, forKey: .requestId)
        genreTagIds = (try? container.decodeIfPresent([Int64].self, forKey: .genreTagIds)) ?? []
        customGenreTags = (try? container.decodeIfPresent([String].self, forKey: .customGenreTags)) ?? []
        protagonist = try container.decode(Character.self, forKey: .protagonist)
        supportingCharacters =
            (try? container.decodeIfPresent([Character].self, forKey: .supportingCharacters)) ?? []
        parentCreationId = try? container.decodeIfPresent(String.self, forKey: .parentCreationId)
        isRegenerated = (try? container.decodeIfPresent(Bool.self, forKey: .isRegenerated)) ?? false
    }

    /// 이 요청의 결과를 다시 만드는 새 요청입니다. 입력은 그대로 쓰고 부모는 이 요청입니다.
    func regenerated(requestId: String) -> StorylineGenerationCommand {
        var next = self
        next.requestId = requestId
        next.parentCreationId = self.requestId
        next.isRegenerated = true
        return next
    }

    /// 내용 거절로 키워드 단계에 돌아갈 때 채울 입력입니다. 요청에 실린 선택만 돌아옵니다.
    var keywordSnapshot: KeywordDraftSnapshot {
        func character(_ value: Character) -> KeywordCharacter {
            KeywordCharacter(
                name: value.name ?? "",
                gender: value.gender,
                selectedTagIds: value.featureTagIds,
                customTags: value.customTags.map { CustomKeyword(name: $0, selected: true) }
            )
        }
        var snapshot = KeywordDraftSnapshot()
        snapshot.selectedGenreTagIds = genreTagIds
        snapshot.customGenreTags = customGenreTags.map { CustomKeyword(name: $0, selected: true) }
        snapshot.protagonist = character(protagonist)
        snapshot.supportingCharacters = supportingCharacters.map(character)
        return snapshot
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
