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

    /// `action`은 `edit`, `cancel`(검토 중 취소), `delete`입니다.
    static func submissionCardClicked(_ submission: StorySubmission, action: String) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_storyList_submissionCard_clicked",
            [
                "submission_id": .string(submission.id), "status": .string(submission.status.rawValue),
                "action": .string(action),
            ]
        )
    }

    /// 이어서 만들기 카드가 단계별로 처음 보였습니다. 일반 제작 초안은 보내지 않습니다.
    static func continueBannerShown(stage: String) -> AnalyticsEvent {
        AnalyticsEvent("client_storyCreate_continueBanner_shown", ["stage": .string(stage)])
    }

    static func continueBannerClicked(stage: String) -> AnalyticsEvent {
        AnalyticsEvent("client_storyCreate_continueBanner_clicked", ["stage": .string(stage)])
    }
}
