import ManyakCommon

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
