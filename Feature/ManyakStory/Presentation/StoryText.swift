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
    static var info: String { String(localized: "story_detail_info", bundle: .module) }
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

    static var like: String { String(localized: "story_detail_like", bundle: .module) }
    static var unlike: String { String(localized: "story_detail_unlike", bundle: .module) }
    static var likeFailed: String { String(localized: "story_detail_like_failed", bundle: .module) }
    static var options: String { String(localized: "story_detail_options", bundle: .module) }
    static var kindMine: String { String(localized: "story_detail_kind_mine", bundle: .module) }
    static var kindStory: String { String(localized: "story_detail_kind_story", bundle: .module) }
    static var edit: String { String(localized: "story_edit_action", bundle: .module) }
    static var delete: String { String(localized: "studio_story_delete", bundle: .module) }
    static var deleteTitle: String { String(localized: "studio_delete_dialog_title", bundle: .module) }
    static var deleteDescription: String { String(localized: "studio_delete_dialog_description", bundle: .module) }
    static var deleted: String { String(localized: "studio_story_deleted", bundle: .module) }
    static var deleting: String { String(localized: "delete_in_progress", bundle: .module) }
    static var deleteFailed: String { String(localized: "studio_story_delete_failed", bundle: .module) }

    static var blockAuthor: String { String(localized: "story_detail_block_author", bundle: .module) }
    static var blockAuthorConfirm: String { String(localized: "story_detail_block_author_confirm", bundle: .module) }
    static var blockAuthorDescription: String {
        String(localized: "story_detail_block_author_description", bundle: .module)
    }
    static var blockAuthorFailed: String { String(localized: "story_detail_block_author_failed", bundle: .module) }
    static var blockingAuthor: String { String(localized: "story_detail_block_author_in_progress", bundle: .module) }
    static var blockAuthorTitle: String { String(localized: "story_detail_block_author_title", bundle: .module) }
    static var authorNotBlockable: String {
        String(localized: "story_detail_block_author_unavailable", bundle: .module)
    }
    static var authorBlocked: String { String(localized: "story_detail_author_blocked", bundle: .module) }
    static var blockedAuthorTitle: String { String(localized: "story_detail_blocked_author_title", bundle: .module) }
    static var blockedAuthorDescription: String {
        String(localized: "story_detail_blocked_author_description", bundle: .module)
    }
    static var unblockAuthor: String { String(localized: "story_detail_unblock_author", bundle: .module) }
    static var unblockAuthorFailed: String { String(localized: "story_detail_unblock_author_failed", bundle: .module) }
    static var authorUnblocked: String { String(localized: "story_detail_author_unblocked", bundle: .module) }

    static var persona: String { String(localized: "story_detail_persona", bundle: .module) }
    static var personaCreate: String { String(localized: "story_detail_persona_create", bundle: .module) }
    static var personaDefault: String { String(localized: "story_detail_persona_default", bundle: .module) }
    static var personaInfo: String { String(localized: "story_detail_persona_info", bundle: .module) }
    static var personaInfoTooltip: String { String(localized: "story_detail_persona_info_tooltip", bundle: .module) }
    static var personaSelect: String { String(localized: "story_detail_persona_select", bundle: .module) }
    static var personaLimitReached: String { String(localized: "persona_limit_reached", bundle: .module) }
    static var startChat: String { String(localized: "story_detail_start_chat", bundle: .module) }
    static var startChatFailed: String { String(localized: "story_detail_start_chat_failed", bundle: .module) }
    static var sheetTitle: String { String(localized: "story_detail_start_sheet_title", bundle: .module) }
    static var sheetDescription: String { String(localized: "story_detail_start_sheet_description", bundle: .module) }
    static var sheetStart: String { String(localized: "story_detail_start_sheet_start", bundle: .module) }
    static var sheetStartSetting: String {
        String(localized: "story_detail_start_sheet_start_setting", bundle: .module)
    }

    static func characterImageMissing(_ name: String) -> String {
        String(format: String(localized: "story_detail_character_image_missing", bundle: .module), name)
    }
}
