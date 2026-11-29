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
}
