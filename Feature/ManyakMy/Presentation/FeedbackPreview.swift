#if DEBUG
    import ManyakAnalytics
    import ManyakCommon
    import SwiftUI

    /// 피드백 확인용 화면입니다. 출시 빌드에는 들어가지 않습니다.
    ///
    /// 요청은 보내지 않습니다. 실행 인자 `-feedbackScenario <succeeds|fails>`로 제출 결과를 고릅니다.
    public struct FeedbackPreview: View {
        private let succeeds = UserDefaults.standard.string(forKey: "feedbackScenario") != "fails"

        public init() {}

        public var body: some View {
            NavigationStack {
                FeedbackScreen(
                    store: FeedbackStore(
                        sender: PreviewFeedback(succeeds: succeeds),
                        analytics: PreviewFeedbackAnalytics()
                    )
                )
            }
        }
    }

    private struct PreviewFeedback: FeedbackSending {
        let succeeds: Bool

        func send(body: String, email: String?) async throws(CancellationError) -> DomainResult<Void> {
            try? await Task.sleep(for: .seconds(1))
            return succeeds ? .success(()) : .failure(.network)
        }
    }

    private struct PreviewFeedbackAnalytics: AnalyticsTracking {
        func track(_ event: AnalyticsEvent) {}
    }
#endif
