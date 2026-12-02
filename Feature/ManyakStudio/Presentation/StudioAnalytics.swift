import ManyakAnalytics

extension AnalyticsEvent {
    /// 제작 탭 진입입니다. 홈은 `original`, 제작 탭은 `created`입니다.
    static let studioViewed = AnalyticsEvent("client_storyList_viewed", ["section": .string("created")])
    static let studioLoadErrorShown = AnalyticsEvent(
        "client_storyList_loadError_shown",
        ["section": .string("created")]
    )
    static let studioCreateButtonClicked = AnalyticsEvent(
        "client_storyList_createButton_clicked",
        ["source": .string("fab")]
    )

    static func studioStoryCardClicked(storyId: String, position: Int) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_storyList_storyCard_clicked",
            ["story_id": .string(storyId), "position": .int(position), "section": .string("created")]
        )
    }

    /// 내 스토리 카드의 유효 노출입니다. 위치는 내 스토리 안에서 0부터입니다.
    static func studioStoryCardImpressed(storyId: String, position: Int) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_storyList_storyCard_impressed",
            ["story_id": .string(storyId), "position": .int(position), "section": .string("created")]
        )
    }

    /// 더보기로 내 스토리 카드 옵션 시트를 열었습니다. 길게 누른 컨텍스트 메뉴는 열림을 알 수 없어 보내지 않습니다.
    static func studioStoryOptionsOpened(storyId: String) -> AnalyticsEvent {
        AnalyticsEvent("client_storyList_storyOptions_opened", ["story_id": .string(storyId)])
    }

    /// 내 스토리 삭제가 성공했습니다. 이미 없는 스토리(404)도 성공입니다.
    static func studioStoryDeleted(storyId: String) -> AnalyticsEvent {
        AnalyticsEvent("client_storyList_story_deleted", ["story_id": .string(storyId)])
    }

    /// `action`은 `edit`, `cancel`(검토 중 취소), `delete`입니다. 취소와 삭제는 확인 전 항목을 고른 때 보냅니다.
    static func submissionCardClicked(_ submission: StorySubmission, action: String) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_storyList_submissionCard_clicked",
            [
                "submission_id": .string(submission.id), "status": .string(submission.status.rawValue),
                "action": .string(action),
            ]
        )
    }

    /// 이어서 만들기 카드가 단계별로 처음 보였습니다. 일반 제작 초안은 `GENERAL_DRAFT`로 보냅니다(Android는 보내지 않음).
    static func continueBannerShown(stage: String) -> AnalyticsEvent {
        AnalyticsEvent("client_storyCreate_continueBanner_shown", ["stage": .string(stage)])
    }

    static func continueBannerClicked(stage: String) -> AnalyticsEvent {
        AnalyticsEvent("client_storyCreate_continueBanner_clicked", ["stage": .string(stage)])
    }
}
