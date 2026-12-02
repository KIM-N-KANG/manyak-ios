import Foundation

/// 일반 제작 등록 요청 본문(`POST stories/general`)입니다. 비어 있는 선택 값은 키를 뺍니다.
///
/// 주인공과 주변 인물의 성별과 특징, 전개 방식과 분량 배분은 서버 설정 글(`storySettings`)의 마크다운으로 합칩니다.
/// 서버 계약의 문장이라 화면 문구 카탈로그에 두지 않습니다.
struct GeneralStoryRequest: Encodable, Equatable, Sendable {
    struct StorySettings: Encodable, Equatable, Sendable {
        let worldSetting: String
        let characterSetting: String
        let userRoleSetting: String
        let ruleSetting: String
    }

    struct StartSetting: Encodable, Equatable, Sendable {
        let name: String
        let prologue: String
        let startSituation: String
        let suggestedInputs: [String]
        /// 엔딩이 없으면 키를 뺍니다.
        let endings: [Ending]?
    }

    struct Ending: Encodable, Equatable, Sendable {
        let name: String
        let requirement: EndingRequirement
        let epilogue: String
    }

    struct EndingRequirement: Encodable, Equatable, Sendable {
        let minTurns: Int
        let achievementCondition: String
    }

    struct MainEvent: Encodable, Equatable, Sendable {
        let name: String
        let description: String
        let keySentence: String
    }

    struct Character: Encodable, Equatable, Sendable {
        let name: String
        let description: String?
        let images: [CharacterImage]
    }

    struct CharacterImage: Encodable, Equatable, Sendable {
        let objectKey: String
        let imageName: String
    }

    let title: String
    let oneLineIntro: String
    let description: String?
    let genres: [String]
    let protagonistName: String?
    let storySettings: StorySettings
    let startSettings: [StartSetting]
    let mainEvents: [MainEvent]
    let visibility: String
    let thumbnailObjectKey: String?
    let characters: [Character]
    /// 접수와 함께 서버가 지울 임시 저장 초안입니다.
    let draftId: String?

    init(form: GeneralStoryForm, draftId: String?) {
        title = form.title.trimmed
        oneLineIntro = form.oneLineIntro.trimmed
        description = form.description.trimmed.nonEmpty
        genres = form.genres.map(\.trimmed)
        protagonistName = form.protagonist.name.trimmed.nonEmpty
        storySettings = Self.settings(form)
        startSettings = form.startSettings.map { start in
            StartSetting(
                name: start.name.trimmed,
                prologue: start.prologue.trimmed,
                startSituation: start.situation.trimmed,
                suggestedInputs: start.suggestedInputs.map(\.trimmed),
                endings: start.endings.isEmpty
                    ? nil
                    : start.endings.map { ending in
                        Ending(
                            name: ending.name.trimmed,
                            requirement: EndingRequirement(
                                minTurns: Int(ending.minTurns.trimmed) ?? 0,
                                achievementCondition: ending.condition.trimmed
                            ),
                            epilogue: ending.epilogue.trimmed
                        )
                    }
            )
        }
        mainEvents = form.mainEvents.map {
            MainEvent(name: $0.name.trimmed, description: $0.description.trimmed, keySentence: $0.keySentence.trimmed)
        }
        visibility = form.isPublic ? "PUBLIC" : "PRIVATE"
        thumbnailObjectKey = form.cover?.objectKey.nonEmpty
        characters = form.supporting.map { character in
            let name = character.name.trimmed
            return Character(
                name: name,
                description: Self.singleLine(character.description).trimmed.nonEmpty,
                images: character.image.flatMap { $0.objectKey.nonEmpty }.map {
                    [CharacterImage(objectKey: $0, imageName: "\(name)_기본")]
                } ?? []
            )
        }
        self.draftId = draftId
    }

    /// 인물 소개는 한 줄 글이라 줄바꿈과 탭을 공백으로 바꿉니다.
    static func singleLine(_ text: String) -> String {
        String(text.map { $0.isNewline || $0 == "\t" ? " " : $0 })
    }

    private static func settings(_ form: GeneralStoryForm) -> StorySettings {
        let world = form.world.trimmed
        let progression = form.progression.trimmed
        var rules: [String] = []
        if !progression.isEmpty { rules.append("# 전개 규칙\n\(progression)") }
        rules.append("# 분량 배분\n묘사 \(form.descriptionRatio) : 대사 \(form.dialogueRatio)")

        // 이름은 서버가 이름 토큰에 쓰므로 주인공 글에 넣지 않습니다.
        var protagonist = ["# 주인공"]
        if let gender = form.protagonist.gender { protagonist.append("## 성별\n\(gender.settingName)") }
        let feature = form.protagonist.feature.trimmed
        if !feature.isEmpty { protagonist.append(feature) }

        let characters = form.supporting.map { character in
            var lines = ["## \(character.name.trimmed)"]
            if let gender = character.gender { lines.append("### 성별\n\(gender.settingName)") }
            let feature = character.feature.trimmed
            if !feature.isEmpty { lines.append(feature) }
            return lines.joined(separator: "\n")
        }
        return StorySettings(
            worldSetting: world.isEmpty ? "" : "# 세계관\n\(world)",
            characterSetting: "# 등장인물\n\n" + characters.joined(separator: "\n\n"),
            userRoleSetting: protagonist.joined(separator: "\n"),
            ruleSetting: rules.joined(separator: "\n\n")
        )
    }
}

extension CharacterGender {
    /// 서버 설정 글에 쓰는 성별 이름입니다.
    fileprivate var settingName: String {
        switch self {
        case .male: "남성"
        case .female: "여성"
        }
    }
}

extension String {
    var nonEmpty: String? { isEmpty ? nil : self }
}
