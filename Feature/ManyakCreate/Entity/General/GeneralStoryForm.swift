import Foundation

/// 일반 제작 폼의 입력입니다. 값은 입력한 그대로 두고 앞뒤 공백 제거와 변환은 검증, 저장과 등록 때 합니다.
public struct GeneralStoryForm: Equatable, Sendable {
    static let ratioTotal = 10
    static let defaultRatio = 5
    static let ratioRange = 1...9
    static let supportingMax = 5
    static let startMax = 3
    static let endingMax = 3
    static let eventMax = 10
    static let genreMax = 8
    static let suggestedInputCount = 3

    public var title = ""
    public var oneLineIntro = ""
    public var world = ""
    public var progression = ""
    /// 묘사 비중입니다. 대사는 `ratioTotal`에서 뺀 값입니다.
    public var descriptionRatio = defaultRatio
    public var protagonist = GeneralCharacter()
    public var supporting = [GeneralCharacter()]
    public var startSettings = [GeneralStartSetting()]
    public var mainEvents: [GeneralMainEvent] = []
    /// 고른 장르 이름입니다. 고른 순서를 지킵니다.
    public var genres: [String] = []
    public var description = ""
    public var isPublic = false
    public var cover: GeneralStoryImage?

    public init() {}

    /// 처음 연 빈 폼과 다른 입력이 있는지입니다. 임시 저장과 이탈 판정이 씁니다.
    public var hasInput: Bool {
        [title, oneLineIntro, world, progression, description].contains(where: \.isNotBlank)
            || descriptionRatio != Self.defaultRatio
            || protagonist.hasInput
            || supporting.contains(where: \.hasInput)
            || startSettings.contains(where: \.hasInput)
            || !mainEvents.isEmpty
            || !genres.isEmpty
            || isPublic
            || cover != nil
    }

    var dialogueRatio: Int { Self.ratioTotal - descriptionRatio }

    /// 올린 이미지 수입니다. 표지와 주변 인물 이미지를 합칩니다.
    var imageCount: Int {
        (cover == nil ? 0 : 1) + supporting.filter { $0.image != nil }.count
    }

    func supporting(_ id: String) -> GeneralCharacter? {
        supporting.first { $0.id == id }
    }

    func start(_ id: String) -> GeneralStartSetting? {
        startSettings.first { $0.id == id }
    }
}

/// 올린 이미지입니다. 저장과 등록은 `objectKey`만 씁니다.
public struct GeneralStoryImage: Equatable, Sendable {
    public var objectKey: String
    /// 서버 초안을 다시 열었을 때의 미리보기 주소입니다.
    public var previewURL: URL?
    /// 이 화면에서 자르고 올린 임시 파일입니다. 미리보기만 이 파일로 그립니다.
    public var localFile: URL?

    public init(objectKey: String, previewURL: URL? = nil, localFile: URL? = nil) {
        self.objectKey = objectKey
        self.previewURL = previewURL
        self.localFile = localFile
    }

    var displayURL: URL? { localFile ?? previewURL }
}

/// 주인공과 주변 인물입니다. 주인공은 이미지와 인물 소개를 쓰지 않습니다.
public struct GeneralCharacter: Equatable, Sendable, Identifiable {
    public var id = UUID().uuidString.lowercased()
    public var name = ""
    public var gender: CharacterGender?
    public var feature = ""
    public var description = ""
    public var image: GeneralStoryImage?

    public init() {}

    var hasInput: Bool {
        name.isNotBlank || gender != nil || feature.isNotBlank || description.isNotBlank || image != nil
    }
}

public struct GeneralStartSetting: Equatable, Sendable, Identifiable {
    public var id = UUID().uuidString.lowercased()
    public var name = ""
    public var prologue = ""
    public var situation = ""
    public var suggestedInputs = Array(repeating: "", count: GeneralStoryForm.suggestedInputCount)
    public var endings: [GeneralEnding] = []

    public init() {}

    var hasInput: Bool {
        [name, prologue, situation].contains(where: \.isNotBlank)
            || suggestedInputs.contains(where: \.isNotBlank)
            || !endings.isEmpty
    }
}

public struct GeneralEnding: Equatable, Sendable, Identifiable {
    public var id = UUID().uuidString.lowercased()
    public var name = ""
    /// 숫자만 받는 입력 그대로입니다. 비어 있을 수 있습니다.
    public var minTurns = ""
    public var condition = ""
    public var epilogue = ""

    public init() {}

    var hasInput: Bool { [name, minTurns, condition, epilogue].contains(where: \.isNotBlank) }
}

public struct GeneralMainEvent: Equatable, Sendable, Identifiable {
    public var id = UUID().uuidString.lowercased()
    public var name = ""
    public var description = ""
    public var keySentence = ""

    public init() {}

    var hasInput: Bool { [name, description, keySentence].contains(where: \.isNotBlank) }
}

extension String {
    var isNotBlank: Bool { !trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
