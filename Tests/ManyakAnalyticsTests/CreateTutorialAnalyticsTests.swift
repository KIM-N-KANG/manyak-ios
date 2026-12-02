import ManyakCommon
import Testing

@testable import ManyakAnalytics

@Suite("간편 제작 첫 진입 안내 이벤트")
struct CreateTutorialAnalyticsTests {
    @Test("노출, 건너뛰기, 완료는 Android와 같은 이름과 프로퍼티로 보낸다")
    func eventNames() {
        #expect(
            AnalyticsEvent(createTutorial: .stepViewed(.additionalInfo))
                == AnalyticsEvent("client_storyCreate_tutorialStep_viewed", ["stage": "additional-info"])
        )
        #expect(
            AnalyticsEvent(createTutorial: .skipped(.intro))
                == AnalyticsEvent("client_storyCreate_tutorialSkipButton_clicked", ["stage": "intro"])
        )
        #expect(
            AnalyticsEvent(createTutorial: .completed(toOriginals: true))
                == AnalyticsEvent("client_storyCreate_tutorial_completed", ["action": "originals"])
        )
        #expect(
            AnalyticsEvent(createTutorial: .completed(toOriginals: false))
                == AnalyticsEvent("client_storyCreate_tutorial_completed", ["action": "close"])
        )
    }
}
