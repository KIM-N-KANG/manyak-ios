import ManyakCommon

extension AnalyticsEvent {
    /// 간편 제작 첫 진입 안내의 이벤트입니다. 간편 제작 화면과 제작 탭이 같은 이름과 프로퍼티로 보냅니다.
    public init(createTutorial report: CreateTutorialReport) {
        switch report {
        case .stepViewed(let stage):
            self.init("client_storyCreate_tutorialStep_viewed", ["stage": .string(stage.rawValue)])
        case .skipped(let stage):
            self.init("client_storyCreate_tutorialSkipButton_clicked", ["stage": .string(stage.rawValue)])
        case .completed(let toOriginals):
            self.init("client_storyCreate_tutorial_completed", ["action": .string(toOriginals ? "originals" : "close")])
        }
    }
}
