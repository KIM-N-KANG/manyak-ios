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

extension CreateTutorialController {
    /// 안내 절차의 노출, 건너뛰기, 완료를 분석 이벤트로 보내는 절차입니다.
    public convenience init(
        progress: (any CreateTutorialProgress)?,
        clock: any AppClock,
        analytics: any AnalyticsTracking
    ) {
        self.init(progress: progress, clock: clock) { analytics.track(AnalyticsEvent(createTutorial: $0)) }
    }
}
