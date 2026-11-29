import Foundation
import ManyakCommon

/// 공지 화면 문구입니다. 원본은 Android `feature/notice`의 문자열입니다.
enum NoticeText {
    static var title: String { String(localized: "notice_title", bundle: .module) }
    static var newBadge: String { String(localized: "notice_new_badge", bundle: .module) }
    static var loading: String { String(localized: "notice_list_loading", bundle: .module) }
    static var empty: String { String(localized: "notice_list_empty", bundle: .module) }
    static var loadFailed: String { String(localized: "notice_load_failed", bundle: .module) }
    static var notFound: String { String(localized: "notice_not_found", bundle: .module) }
    static var notFoundDescription: String { String(localized: "notice_not_found_description", bundle: .module) }
    static var backToList: String { String(localized: "notice_back_to_list", bundle: .module) }

    static func publishedAt(_ date: Date) -> String {
        String(format: String(localized: "notice_published_at", bundle: .module), SeoulDate.dayString(from: date))
    }

    static func updatedAt(_ date: Date) -> String {
        String(format: String(localized: "notice_updated_at", bundle: .module), SeoulDate.dayString(from: date))
    }

    static func tag(_ tag: NoticeTag) -> String {
        switch tag {
        case .service: String(localized: "notice_tag_service", bundle: .module)
        case .update: String(localized: "notice_tag_update", bundle: .module)
        case .maintenance: String(localized: "notice_tag_maintenance", bundle: .module)
        case .event: String(localized: "notice_tag_event", bundle: .module)
        case .promotion: String(localized: "notice_tag_promotion", bundle: .module)
        }
    }
}
