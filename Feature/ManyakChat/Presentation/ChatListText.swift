import Foundation

/// 채팅 목록 문구입니다. Android `feature/chat`의 문자열과 같은 키와 문장입니다.
enum ChatListText {
    static var empty: String { String(localized: "chat_list_empty_title", bundle: .module) }
    static var loading: String { String(localized: "chat_list_loading", bundle: .module) }
    static var emptyPreview: String { String(localized: "chat_list_preview_empty", bundle: .module) }
    /// 카드 옵션 시트 제목 위의 종류입니다.
    static var cardKind: String { String(localized: "chat_list_card_kind", bundle: .module) }
    /// 더보기 버튼의 접근성 이름입니다.
    static var cardOptions: String { String(localized: "chat_list_card_options", bundle: .module) }

    static func turnCount(_ formatted: String) -> String {
        String(format: String(localized: "chat_list_turn_count_description", bundle: .module), formatted)
    }

    static func updatedAt(_ time: String) -> String {
        String(format: String(localized: "chat_list_updated_at_description", bundle: .module), time)
    }
}
