import ManyakAnalytics
import ManyakCommon

// 채팅 목록과 채팅방도 참조 스토리를 신고하므로 모든 진입에서 대상 종류는 story입니다.
private let storyTarget: AnalyticsValue = "story"

extension AnalyticsEvent {
    static func reportSheetOpened(storyId: String, source: StoryReportSource) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_report_sheet_opened",
            ["target_type": storyTarget, "target_id": .string(storyId), "source": .string(source.rawValue)]
        )
    }

    /// 상세 원문은 싣지 않고 전송 변환 뒤 상세가 있는지만 싣습니다.
    static func reportSubmitted(_ submission: StoryReportSubmission) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_report_submitted",
            [
                "target_type": storyTarget,
                "target_id": .string(submission.storyId),
                "reason": .string(submission.reason.rawValue),
                "has_detail": .bool(submission.detail != nil),
            ]
        )
    }

    static func reportFailed(_ error: DomainError) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_report_failed",
            ["target_type": storyTarget, "error_type": .string(error.analyticsErrorType)]
        )
    }
}
