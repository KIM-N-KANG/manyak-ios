import ManyakAnalytics

extension AnalyticsEvent {
    /// 상세 화면 진입입니다. 위에 쌓은 화면에서 돌아올 때는 다시 보내지 않습니다.
    static func storyDetailViewed(storyId: String) -> AnalyticsEvent {
        AnalyticsEvent("client_storyDetail_viewed", ["story_id": .string(storyId)])
    }

    static func storyDetailThumbnailClicked(storyId: String) -> AnalyticsEvent {
        AnalyticsEvent("client_storyDetail_thumbnail_clicked", ["story_id": .string(storyId)])
    }

    /// 주변 인물 이미지만 셉니다. 상황 설명 속 장면 이미지는 보내지 않습니다.
    static func storyDetailCharacterImageClicked(storyId: String) -> AnalyticsEvent {
        AnalyticsEvent("client_storyDetail_characterImage_clicked", ["story_id": .string(storyId)])
    }

    static func storyDetailStartSettingSelected(storyId: String, startSettingId: String) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_storyDetail_startSetting_selected",
            ["story_id": .string(storyId), "start_setting_id": .string(startSettingId)]
        )
    }

    static func storyDetailStoryDeleted(storyId: String) -> AnalyticsEvent {
        AnalyticsEvent("client_storyDetail_story_deleted", ["story_id": .string(storyId)])
    }
}
