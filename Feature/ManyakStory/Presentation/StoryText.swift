import Foundation

/// 스토리 상세 문구입니다.
enum StoryDetailText {
    static var author: String { String(localized: "story_detail_author", bundle: .module) }
    static var characters: String { String(localized: "story_detail_characters", bundle: .module) }
    static var characterNext: String { String(localized: "story_detail_character_next", bundle: .module) }
    static var characterPrevious: String { String(localized: "story_detail_character_previous", bundle: .module) }
    static var createdAt: String { String(localized: "story_detail_created_at", bundle: .module) }
    static var description: String { String(localized: "story_detail_description", bundle: .module) }
    static var endingsInfo: String { String(localized: "story_detail_endings_info", bundle: .module) }
    static var endingsInfoTooltip: String { String(localized: "story_detail_endings_info_tooltip", bundle: .module) }
    static var notFound: String { String(localized: "story_detail_not_found", bundle: .module) }
    static var endings: String { String(localized: "story_detail_start_setting_endings", bundle: .module) }
    static var settingName: String { String(localized: "story_detail_start_setting_name", bundle: .module) }
    static var settingNameInfo: String { String(localized: "story_detail_start_setting_name_info", bundle: .module) }
    static var settingNameInfoTooltip: String {
        String(localized: "story_detail_start_setting_name_info_tooltip", bundle: .module)
    }
    static var settingSelect: String { String(localized: "story_detail_start_setting_select", bundle: .module) }
    static var situation: String { String(localized: "story_detail_start_setting_situation", bundle: .module) }
    static var startSettings: String { String(localized: "story_detail_start_settings", bundle: .module) }
    static var thumbnailOpen: String { String(localized: "story_detail_thumbnail_open", bundle: .module) }
    static var visibility: String { String(localized: "story_detail_visibility", bundle: .module) }
    static var visibilityPublic: String { String(localized: "story_detail_visibility_public", bundle: .module) }
    static var visibilityPrivate: String { String(localized: "story_detail_visibility_private", bundle: .module) }

    static func characterImageMissing(_ name: String) -> String {
        String(format: String(localized: "story_detail_character_image_missing", bundle: .module), name)
    }
}
