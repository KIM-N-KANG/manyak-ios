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

    /// `persona_type`은 기본 주인공이면 `default`, 내 페르소나면 `persona`입니다. 이름과 소개는 싣지 않습니다.
    static func storyDetailChatStartButtonClicked(storyId: String, personaId: String?) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_storyDetail_chatStartButton_clicked",
            ["story_id": .string(storyId), "persona_type": .string(personaId == nil ? "default" : "persona")]
        )
    }

    static func storyDetailPersonaSelected(storyId: String, personaId: String?) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_storyDetail_persona_selected",
            ["story_id": .string(storyId), "persona_type": .string(personaId == nil ? "default" : "persona")]
        )
    }

    /// 10개 상한에 막혀 이동하지 않아도 보냅니다.
    static func storyDetailPersonaCreateButtonClicked(storyId: String) -> AnalyticsEvent {
        AnalyticsEvent("client_storyDetail_personaCreateButton_clicked", ["story_id": .string(storyId)])
    }
}
