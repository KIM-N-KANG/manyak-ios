import Foundation

/// 서버가 돌려주는 일반 제작 입력입니다. 수정 폼(`GET stories/{id}/edit`)과 제출본 상세의 `payload`가 같은 모양입니다.
///
/// 빠진 값은 빈 값으로 읽습니다. 설정 글은 마크다운 그대로 두고 폼으로 풀 때 나눕니다.
struct GeneralStoryContent: Decodable, Equatable, Sendable {
    struct Settings: Codable, Equatable, Sendable {
        var worldSetting = ""
        var characterSetting = ""
        var userRoleSetting = ""
        var ruleSetting = ""
    }

    struct Start: Decodable, Equatable, Sendable {
        var id: String?
        var name = ""
        var prologue = ""
        var startSituation = ""
        var suggestedInputs: [String] = []
        var endings: [Ending] = []
    }

    struct Ending: Decodable, Equatable, Sendable {
        var name = ""
        var minTurns: Int?
        var achievementCondition = ""
        var epilogue = ""
    }

    struct Event: Decodable, Equatable, Sendable {
        var name = ""
        var description = ""
        var keySentence = ""
    }

    struct Character: Decodable, Equatable, Sendable {
        var id: String?
        var name = ""
        var description: String?
        var images: [Image] = []
    }

    struct Image: Decodable, Equatable, Sendable {
        var id: String?
        var imageName = ""
        var imageUrl: String?
        var objectKey: String?
    }

    var title = ""
    var oneLineIntro = ""
    var description: String?
    var genres: [String] = []
    var protagonistName: String?
    var storySettings = Settings()
    var startSettings: [Start] = []
    var mainEvents: [Event] = []
    var visibility = "PRIVATE"
    var thumbnailUrl: String?
    var thumbnailObjectKey: String?
    var characters: [Character] = []

    init() {}
}

// 서버 응답이라 빠진 키와 null을 기본값으로 읽습니다.

extension GeneralStoryContent {
    private enum Keys: String, CodingKey {
        case title, oneLineIntro, description, genres, protagonistName, storySettings, startSettings, mainEvents
        case visibility, thumbnailUrl, thumbnailObjectKey, characters
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        title = container.lenient(String.self, .title) ?? ""
        oneLineIntro = container.lenient(String.self, .oneLineIntro) ?? ""
        description = container.lenient(String.self, .description)
        genres = container.lenient([String].self, .genres) ?? []
        protagonistName = container.lenient(String.self, .protagonistName)
        storySettings = container.lenient(Settings.self, .storySettings) ?? Settings()
        startSettings = container.lenient([Start].self, .startSettings) ?? []
        mainEvents = container.lenient([Event].self, .mainEvents) ?? []
        visibility = container.lenient(String.self, .visibility) ?? "PRIVATE"
        thumbnailUrl = container.lenient(String.self, .thumbnailUrl)
        thumbnailObjectKey = container.lenient(String.self, .thumbnailObjectKey)
        characters = container.lenient([Character].self, .characters) ?? []
    }
}

extension GeneralStoryContent.Settings {
    private enum Keys: String, CodingKey {
        case worldSetting, characterSetting, userRoleSetting, ruleSetting
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        worldSetting = container.lenient(String.self, .worldSetting) ?? ""
        characterSetting = container.lenient(String.self, .characterSetting) ?? ""
        userRoleSetting = container.lenient(String.self, .userRoleSetting) ?? ""
        ruleSetting = container.lenient(String.self, .ruleSetting) ?? ""
    }
}

extension GeneralStoryContent.Start {
    private enum Keys: String, CodingKey {
        case id, name, prologue, startSituation, suggestedInputs, endings
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        id = container.lenient(String.self, .id)
        name = container.lenient(String.self, .name) ?? ""
        prologue = container.lenient(String.self, .prologue) ?? ""
        startSituation = container.lenient(String.self, .startSituation) ?? ""
        suggestedInputs = container.lenient([String].self, .suggestedInputs) ?? []
        endings = container.lenient([GeneralStoryContent.Ending].self, .endings) ?? []
    }
}

extension GeneralStoryContent.Ending {
    private enum Keys: String, CodingKey {
        case name, requirement, epilogue
    }

    private struct Requirement: Decodable {
        let minTurns: Int?
        let achievementCondition: String?
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        name = container.lenient(String.self, .name) ?? ""
        let requirement = container.lenient(Requirement.self, .requirement)
        minTurns = requirement?.minTurns
        achievementCondition = requirement?.achievementCondition ?? ""
        epilogue = container.lenient(String.self, .epilogue) ?? ""
    }
}

extension GeneralStoryContent.Event {
    private enum Keys: String, CodingKey {
        case name, description, keySentence
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        name = container.lenient(String.self, .name) ?? ""
        description = container.lenient(String.self, .description) ?? ""
        keySentence = container.lenient(String.self, .keySentence) ?? ""
    }
}

extension GeneralStoryContent.Character {
    private enum Keys: String, CodingKey {
        case id, name, description, images
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        id = container.lenient(String.self, .id)
        name = container.lenient(String.self, .name) ?? ""
        description = container.lenient(String.self, .description)
        images = container.lenient([GeneralStoryContent.Image].self, .images) ?? []
    }
}

extension GeneralStoryContent.Image {
    private enum Keys: String, CodingKey {
        case id, imageName, imageUrl, objectKey
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: Keys.self)
        id = container.lenient(String.self, .id)
        imageName = container.lenient(String.self, .imageName) ?? ""
        imageUrl = container.lenient(String.self, .imageUrl)
        objectKey = container.lenient(String.self, .objectKey)
    }
}

/// 검수 결과입니다. 제출본 상세와 수정 폼의 `submission`이 같은 모양입니다.
public struct GeneralReview: Equatable, Sendable {
    enum Status: String, Sendable {
        case pending = "PENDING"
        case approved = "APPROVED"
        case rejected = "REJECTED"
        case failed = "FAILED"
    }

    /// 칸 경로와 사용자에게 보일 사유입니다. 경로는 받은 입력(`payload`)의 배열 순번을 씁니다.
    struct Issue: Equatable, Sendable {
        let path: String
        let reason: String
    }

    struct ImageError: Equatable, Sendable {
        let path: String
        let errorCode: String
    }

    let submissionId: String
    let status: Status
    var issues: [Issue] = []
    var imageErrors: [ImageError] = []

    /// 반려와 실패입니다. 같은 제출본을 고쳐 다시 보냅니다.
    var canResubmit: Bool { status == .rejected || status == .failed }
}

/// 제출본 상세(`GET stories/submissions/{id}`)입니다.
struct GeneralSubmission: Equatable, Sendable {
    let review: GeneralReview
    /// 승인되어 만들어진 스토리입니다. 신규 등록의 승인 전에는 없습니다.
    let storyId: String?
    let content: GeneralStoryContent
}

/// 수정 폼(`GET stories/{id}/edit`)입니다. 아직 승인되지 않은 수정 제출본이 있으면 그 입력을 반영한 값입니다.
struct GeneralEditForm: Equatable, Sendable {
    let content: GeneralStoryContent
    let review: GeneralReview?
}

extension GeneralReview {
    /// 서버가 내려 준 검수 메타를 읽습니다. 모르는 상태 값이면 `nil`입니다.
    init?(submissionId: String?, status: String?, issues: [Issue], imageErrors: [ImageError]) {
        guard let submissionId, !submissionId.isEmpty, let status = status.flatMap(Status.init(rawValue:)) else {
            return nil
        }
        self.init(submissionId: submissionId, status: status, issues: issues, imageErrors: imageErrors)
    }
}

extension KeyedDecodingContainer {
    /// 키가 없거나 null이거나 타입이 달라도 실패하지 않고 `nil`입니다.
    fileprivate func lenient<T: Decodable>(_ type: T.Type, _ key: Key) -> T? {
        (try? decodeIfPresent(type, forKey: key)) ?? nil
    }
}
