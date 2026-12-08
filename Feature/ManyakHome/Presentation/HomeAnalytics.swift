import ManyakAnalytics
import ManyakCommon

/// 스토리 카드 이벤트의 `section`입니다. 제작 탭의 `created`는 제작 기능이 보냅니다.
enum StoryCardSection: String {
    case original
    case explore
    case search
}

extension AnalyticsEvent {
    /// 홈 탭 진입입니다. 앱은 홈과 제작 탭을 `section`으로 나눕니다.
    static let storyListViewed = AnalyticsEvent("client_storyList_viewed", ["section": .string("original")])
    /// 홈의 첫 조회 실패 화면이 보였습니다. 새로고침 실패는 보내지 않습니다.
    static let storyListLoadErrorShown = AnalyticsEvent(
        "client_storyList_loadError_shown",
        ["section": .string("original")]
    )

    static func storyCardClicked(storyId: String, position: Int, section: StoryCardSection) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_storyList_storyCard_clicked",
            ["story_id": .string(storyId), "position": .int(position), "section": .string(section.rawValue)]
        )
    }

    static func storyCardImpressed(storyId: String, position: Int, section: StoryCardSection) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_storyList_storyCard_impressed",
            ["story_id": .string(storyId), "position": .int(position), "section": .string(section.rawValue)]
        )
    }
}
