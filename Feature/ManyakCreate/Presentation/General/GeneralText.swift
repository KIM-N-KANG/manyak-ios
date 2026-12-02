import Foundation

/// 일반 제작 폼의 탭 이름, 칸 이름과 오류 문구입니다.
enum GeneralText {
    static func tab(_ tab: GeneralTab) -> String {
        switch tab {
        case .profile: CreateText.text("general_tab_profile")
        case .settings: CreateText.text("general_tab_settings")
        case .protagonist: CreateText.text("general_tab_protagonist")
        case .supporting: CreateText.text("general_tab_supporting")
        case .start: CreateText.text("general_tab_start")
        case .events: CreateText.text("general_tab_events")
        case .publish: CreateText.text("general_tab_publish")
        }
    }

    /// 칸 이름입니다. 이름표와 오류 문구가 같이 씁니다.
    static func name(_ field: GeneralField) -> String {
        CreateText.text(key: nameKey(field))
    }

    static func gender(_ gender: CharacterGender) -> String {
        switch gender {
        case .male: CreateText.text("create_gender_male")
        case .female: CreateText.text("create_gender_female")
        }
    }

    /// 칸 아래 오류 문구입니다. 칸 이름의 받침에 맞춰 조사를 고릅니다.
    static func error(_ reason: GeneralErrorReason, field: GeneralField) -> String {
        let name = name(field)
        let hasFinal = hasFinalConsonant(name)
        switch reason {
        case .required:
            if case .suggestedInput = field { return CreateText.text("general_error_suggestions") }
            return CreateText.format(hasFinal ? "general_error_required_final" : "general_error_required", name)
        case .tooShort:
            return CreateText.format(hasFinal ? "general_error_short_final" : "general_error_short", name)
        case .tooLong(let limit):
            return CreateText.format("general_error_long", name, limit)
        case .duplicate:
            return CreateText.text("create_error_duplicate_name")
        case .invalidNumber:
            return CreateText.text("general_error_turns")
        case .genderRequired:
            return CreateText.text("general_error_gender")
        case .genreRequired:
            return CreateText.text("general_error_genres")
        case .invalidGenre:
            return CreateText.text("general_error_genre_invalid")
        case .invalidCount:
            return CreateText.text("general_error_count")
        case .nameTokenNeedsName:
            return CreateText.text("general_error_name_token")
        case .review(let text):
            return text
        }
    }

    /// 마지막 글자가 받침 있는 한글 음절인지입니다.
    static func hasFinalConsonant(_ text: String) -> Bool {
        guard let scalar = text.unicodeScalars.last, (0xAC00...0xD7A3).contains(scalar.value) else { return false }
        return (scalar.value - 0xAC00) % 28 != 0
    }

    // 칸 종류마다 문구 키 하나라 나누면 오히려 따라가기 어렵습니다.
    // swiftlint:disable:next cyclomatic_complexity
    private static func nameKey(_ field: GeneralField) -> String {
        switch field {
        case .title: "general_title"
        case .intro: "general_intro"
        case .world: "general_world"
        case .progression: "general_progression"
        case .protagonistName, .characterName: "general_name"
        case .protagonistGender, .characterGender: "general_gender"
        case .protagonistFeature, .characterFeature: "general_feature"
        case .supportingCount: "general_items"
        case .characterDescription: "general_character_description"
        case .startName: "general_start_name"
        case .prologue: "general_prologue"
        case .situation: "general_situation"
        case .suggestedInput: "general_suggested_input"
        case .endingName: "general_ending_name"
        case .minTurns: "general_min_turns"
        case .condition: "general_condition"
        case .epilogue: "general_epilogue"
        case .eventName: "general_event_name"
        case .eventDescription: "general_event_description"
        case .keySentence: "general_key_sentence"
        case .genres: "general_genres"
        case .description: "general_description"
        case .cover: "general_cover"
        case .characterImage: "general_character_image"
        }
    }
}
