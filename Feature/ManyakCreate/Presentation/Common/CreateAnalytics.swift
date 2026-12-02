import ManyakAnalytics

extension AnalyticsEvent {
    static let createViewed = AnalyticsEvent("client_storyCreate_viewed")
    static let storyGenerationRequested = AnalyticsEvent("client_storyCreate_storyGeneration_requested")

    static func createStepViewed(name: String, number: Int) -> AnalyticsEvent {
        AnalyticsEvent("client_storyCreate_step_viewed", ["step_name": .string(name), "step_number": .int(number)])
    }

    static func createExitClicked(stepName: String, stepNumber: Int) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_storyCreate_exitButton_clicked",
            ["step_name": .string(stepName), "step_number": .int(stepNumber)]
        )
    }

    static func tagCategorySelected(from: StoryTagCategory, to: StoryTagCategory) -> AnalyticsEvent {
        let all = StoryTagCategory.allCases
        let forward = (all.firstIndex(of: to) ?? 0) > (all.firstIndex(of: from) ?? 0)
        return AnalyticsEvent(
            "client_storyCreate_tagCategory_selected",
            [
                "from_category": .string(from.rawValue), "to_category": .string(to.rawValue),
                "direction": .string(forward ? "forward" : "backward"),
            ]
        )
    }

    static func addTagSubmitted(category: StoryTagCategory) -> AnalyticsEvent {
        AnalyticsEvent("client_storyCreate_addTag_submitted", ["category": .string(category.rawValue)])
    }

    /// 방식 선택입니다. `method`는 `simple` 또는 `general`입니다.
    static func methodOptionSelected(_ method: String) -> AnalyticsEvent {
        AnalyticsEvent("client_storyCreate_methodOption_selected", ["method": .string(method)])
    }
}
