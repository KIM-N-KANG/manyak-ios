import Foundation

/// 채팅방 문구입니다. Android `feature/chat`의 문자열과 같은 키와 문장입니다.
/// 뒤로 버튼의 "뒤로"는 Android `core/designsystem`의 `detail_header_back`과 같은 문장입니다.
enum ChatText {
    static var aiNotice: String { String(localized: "chat_room_ai_notice", bundle: .module) }
    static var back: String { String(localized: "chat_room_back", bundle: .module) }
    static var deletedStory: String { String(localized: "chat_list_deleted_story", bundle: .module) }
    static var loadError: String { String(localized: "chat_room_load_error", bundle: .module) }

    static func endingBadge(_ name: String) -> String {
        String(format: String(localized: "chat_room_ending_badge", bundle: .module), name)
    }

    static var addSituation: String { String(localized: "chat_composer_add_situation", bundle: .module) }
    static var addDialogue: String { String(localized: "chat_composer_add_dialogue", bundle: .module) }
    static var situationLabel: String { String(localized: "chat_composer_situation_label", bundle: .module) }
    static var dialogueLabel: String { String(localized: "chat_composer_dialogue_label", bundle: .module) }
    static var situationPlaceholder: String {
        String(localized: "chat_composer_situation_placeholder", bundle: .module)
    }
    static var dialoguePlaceholder: String {
        String(localized: "chat_composer_dialogue_placeholder", bundle: .module)
    }
    static var plainPlaceholder: String { String(localized: "chat_composer_plain_placeholder", bundle: .module) }
    static var removeBlock: String { String(localized: "chat_composer_remove_block", bundle: .module) }
    static var removeBlockTitle: String { String(localized: "chat_composer_remove_block_title", bundle: .module) }
    static var removeBlockDescription: String {
        String(localized: "chat_composer_remove_block_description", bundle: .module)
    }
    static var removeBlockConfirm: String { String(localized: "chat_composer_remove_block_confirm", bundle: .module) }
    static var inputLocked: String { String(localized: "chat_composer_locked_streaming", bundle: .module) }
    static var send: String { String(localized: "chat_composer_send", bundle: .module) }
    static var sendRandom: String { String(localized: "chat_composer_send_random", bundle: .module) }
    static var receiving: String { String(localized: "chat_composer_streaming", bundle: .module) }
}
