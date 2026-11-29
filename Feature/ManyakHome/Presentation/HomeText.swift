import Foundation

/// 홈 탭 묶음(홈, 탐색, 검색)의 문구입니다.
enum HomeText {
    static var loading: String { String(localized: "home_loading", bundle: .module) }
    static var storiesEmpty: String { String(localized: "home_stories_empty", bundle: .module) }
    static var searchLabel: String { String(localized: "search_label", bundle: .module) }
    static var searchPlaceholder: String { String(localized: "search_placeholder", bundle: .module) }
    static var searchClear: String { String(localized: "search_clear", bundle: .module) }
    static var searchQueryTooShort: String { String(localized: "search_query_too_short", bundle: .module) }
    static var searchEmpty: String { String(localized: "search_empty", bundle: .module) }
    static var searchLoadFailed: String { String(localized: "search_load_failed", bundle: .module) }
    static var searchRecentTitle: String { String(localized: "search_recent_title", bundle: .module) }
    static var searchRecentClear: String { String(localized: "search_recent_clear", bundle: .module) }
    static var searchGenreTitle: String { String(localized: "search_genre_title", bundle: .module) }

    static func searchRecentRemove(_ term: String) -> String {
        String(format: String(localized: "search_recent_remove", bundle: .module), term)
    }
}
