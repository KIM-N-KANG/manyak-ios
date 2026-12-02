import Foundation

/// 알림함 문구입니다. 원본은 Android `feature/notification`의 문자열입니다.
enum InboxText {
    static var title: String { String(localized: "inbox_title", bundle: .module) }
    static var headerUnread: String { String(localized: "inbox_header_unread", bundle: .module) }
    static var unreadTab: String { String(localized: "inbox_unread_tab", bundle: .module) }
    static var unread: String { String(localized: "inbox_unread", bundle: .module) }
    static var readAll: String { String(localized: "inbox_read_all", bundle: .module) }
    static var markRead: String { String(localized: "inbox_mark_read", bundle: .module) }
    static var readFailed: String { String(localized: "inbox_read_failed", bundle: .module) }
    static var loadFailed: String { String(localized: "inbox_load_failed", bundle: .module) }
    static var loading: String { String(localized: "inbox_loading", bundle: .module) }
    static var settings: String { String(localized: "notification_settings_title", bundle: .module) }

    static func category(_ category: NotificationCategory) -> String {
        switch category {
        case .news: String(localized: "inbox_news", bundle: .module)
        case .activity: String(localized: "inbox_activity", bundle: .module)
        }
    }

    static func empty(_ category: NotificationCategory) -> (title: String, description: String) {
        switch category {
        case .news:
            (
                String(localized: "inbox_empty_news", bundle: .module),
                String(localized: "inbox_empty_news_description", bundle: .module)
            )
        case .activity:
            (
                String(localized: "inbox_empty_activity", bundle: .module),
                String(localized: "inbox_empty_activity_description", bundle: .module)
            )
        }
    }

    /// 공지 태그가 있으면 유형보다 앞섭니다. 둘 다 모르면 라벨을 숨깁니다.
    static func label(type: String, noticeTag: String?) -> String? {
        switch noticeTag {
        case "SERVICE": return String(localized: "inbox_tag_service", bundle: .module)
        case "UPDATE": return String(localized: "inbox_tag_update", bundle: .module)
        case "MAINTENANCE": return String(localized: "inbox_tag_maintenance", bundle: .module)
        case "EVENT": return String(localized: "inbox_tag_event", bundle: .module)
        case "PROMOTION": return String(localized: "inbox_tag_promotion", bundle: .module)
        default: break
        }
        switch type {
        case "NOTICE": return String(localized: "inbox_notice", bundle: .module)
        case "PROMOTION": return String(localized: "inbox_promotion", bundle: .module)
        case "STORY_COMPLETED": return String(localized: "inbox_story_completed", bundle: .module)
        case "STORY_MODERATION_COMPLETED": return String(localized: "inbox_review_completed", bundle: .module)
        case "ATTENDANCE_REMINDER": return String(localized: "inbox_attendance", bundle: .module)
        case "CREDIT_EXPIRY_REMINDER": return String(localized: "inbox_credit_expiry", bundle: .module)
        case "STORY_TAKEN_DOWN": return String(localized: "inbox_story_taken_down", bundle: .module)
        default: return nil
        }
    }
}
