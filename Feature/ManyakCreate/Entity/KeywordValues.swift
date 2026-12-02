import Foundation

/// 간편 제작 키워드의 분류입니다. 선언 순서가 탭 순서입니다.
public enum StoryTagCategory: String, CaseIterable, Codable, Sendable {
    case genre = "GENRE"
    case protagonist = "PROTAGONIST"
    case supportingCharacter = "SUPPORTING_CHARACTER"

    var previous: StoryTagCategory? {
        let all = Self.allCases
        guard let index = all.firstIndex(of: self), index > 0 else { return nil }
        return all[index - 1]
    }

    var next: StoryTagCategory? {
        let all = Self.allCases
        guard let index = all.firstIndex(of: self), index + 1 < all.count else { return nil }
        return all[index + 1]
    }

    /// 장르와 주인공은 생성 전에 반드시 골라야 합니다.
    var isRequired: Bool { self != .supportingCharacter }
}

/// 서버가 주는 인물 특징 키워드입니다.
public struct StoryTag: Equatable, Hashable, Sendable, Identifiable {
    public let id: Int64
    public let name: String
    public let category: StoryTagCategory
}

/// 제공 장르입니다.
public struct Genre: Equatable, Hashable, Sendable, Identifiable {
    public let id: Int64
    public let name: String
}

/// 전체 제공 장르와 대표 장르입니다.
public struct GenreCatalog: Equatable, Sendable {
    public let genres: [Genre]
    public let featured: [Genre]

    func contains(_ id: Int64) -> Bool { genres.contains { $0.id == id } }
    func genre(_ id: Int64) -> Genre? { genres.first { $0.id == id } }
}

/// 인물 성별입니다. 고르지 않으면 서버가 무작위로 정합니다. 원시 값은 서버 계약과 저장 JSON 값입니다.
public enum CharacterGender: String, Codable, Sendable, CaseIterable {
    case male = "MALE"
    case female = "FEMALE"
}

/// 사용자가 직접 넣은 키워드입니다. 선택을 풀어도 목록에 남습니다.
public struct CustomKeyword: Equatable, Hashable, Codable, Sendable {
    public var name: String
    public var selected: Bool
}

/// 키워드 단계의 인물 입력입니다. 저장 JSON의 키 이름은 Android, 웹과 같습니다.
public struct KeywordCharacter: Equatable, Codable, Sendable {
    public var name: String = ""
    public var gender: CharacterGender?
    public var selectedTagIds: [Int64] = []
    public var customTags: [CustomKeyword] = []

    /// 선택한 특징 수입니다. 직접 넣은 키워드는 선택한 것만 셉니다.
    var featureCount: Int { selectedTagIds.count + customTags.filter(\.selected).count }

    var hasInput: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || gender != nil || !selectedTagIds.isEmpty
            || !customTags.isEmpty
    }

    private enum CodingKeys: String, CodingKey {
        case name, gender, selectedTagIds, customTags
    }

    public init(
        name: String = "",
        gender: CharacterGender? = nil,
        selectedTagIds: [Int64] = [],
        customTags: [CustomKeyword] = []
    ) {
        self.name = name
        self.gender = gender
        self.selectedTagIds = selectedTagIds
        self.customTags = customTags
    }

    /// 빠진 키는 기본값, 모르는 성별은 무작위로 읽습니다.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = (try? container.decodeIfPresent(String.self, forKey: .name)) ?? ""
        gender = (try? container.decodeIfPresent(String.self, forKey: .gender)).flatMap(CharacterGender.init(rawValue:))
        selectedTagIds = (try? container.decodeIfPresent([Int64].self, forKey: .selectedTagIds)) ?? []
        customTags = (try? container.decodeIfPresent([CustomKeyword].self, forKey: .customTags)) ?? []
    }
}

/// 키워드 단계의 저장 입력입니다. 기기 기록 `keywordSnapshot` 열과 서버 초안 KEYWORD_DRAFT payload v1이 같은 형식입니다.
public struct KeywordDraftSnapshot: Equatable, Codable, Sendable {
    public var selectedGenreTagIds: [Int64] = []
    /// 대표 밖에서 고른 장르를 처음 고른 순서로 둡니다. 해제해도 칩 자리를 지킵니다.
    public var addedGenreTagIds: [Int64] = []
    /// 이전 버전의 직접 입력 장르입니다. 새로 만들지 않고 읽은 값만 보존합니다.
    public var customGenreTags: [CustomKeyword] = []
    public var protagonist = KeywordCharacter()
    public var supportingCharacters: [KeywordCharacter] = []

    var hasInput: Bool {
        !selectedGenreTagIds.isEmpty || !addedGenreTagIds.isEmpty || !customGenreTags.isEmpty || protagonist.hasInput
            || supportingCharacters.contains(where: \.hasInput)
    }

    public init() {}

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        selectedGenreTagIds = (try? container.decodeIfPresent([Int64].self, forKey: .selectedGenreTagIds)) ?? []
        addedGenreTagIds = (try? container.decodeIfPresent([Int64].self, forKey: .addedGenreTagIds)) ?? []
        customGenreTags = (try? container.decodeIfPresent([CustomKeyword].self, forKey: .customGenreTags)) ?? []
        protagonist =
            (try? container.decodeIfPresent(KeywordCharacter.self, forKey: .protagonist)) ?? KeywordCharacter()
        supportingCharacters =
            (try? container.decodeIfPresent([KeywordCharacter].self, forKey: .supportingCharacters)) ?? []
    }
}
