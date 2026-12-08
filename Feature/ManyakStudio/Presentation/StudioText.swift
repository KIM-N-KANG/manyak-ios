import Foundation
import ManyakCommon

/// 제작 탭 문구입니다. Android `feature/studio`와 같은 키와 문장입니다.
enum StudioText {
    static var createStory: String { text("studio_create_story") }
    static var createStoryShort: String { text("studio_create_story_short") }
    static var loading: String { text("studio_loading") }
    static var empty: String { text("studio_stories_empty") }
    static var sectionProgress: String { text("studio_section_progress") }
    static var sectionStories: String { text("studio_section_stories") }
    static var draftLimit: String { text("studio_draft_limit") }
    static var completionFailed: String { text("studio_completion_failed") }
    static var draftTitle: String { text("studio_progress_draft_title") }
    static var resume: String { text("studio_progress_resume") }
    static var completingTitle: String { text("studio_progress_completing_title") }
    static var completingDescription: String { text("studio_progress_completing_description") }
    static var completingState: String { text("studio_progress_completing_state") }
    static var completedTitle: String { text("studio_progress_completed_title") }
    static var completedDescription: String { text("studio_progress_completed_description") }
    static var visibilityPublic: String { text("studio_story_visibility_public") }
    static var visibilityPrivate: String { text("studio_story_visibility_private") }
    static var submissionFallbackTitle: String { text("studio_submission_fallback_title") }
    static var editStory: String { text("studio_edit_story") }
    static var kindStory: String { text("studio_card_kind_story") }
    static var kindProgress: String { text("studio_card_kind_progress") }
    static var more: String { text("studio_story_more") }
    static var submissionMore: String { text("studio_submission_more") }
    static var delete: String { text("studio_story_delete") }
    static var deleting: String { text("delete_in_progress") }
    static var storyDeleteTitle: String { text("studio_delete_dialog_title") }
    static var storyDeleteDescription: String { text("studio_delete_dialog_description") }
    static var draftDeleteTitle: String { text("studio_progress_delete_dialog_title") }
    static var draftDeleteDescription: String { text("studio_progress_delete_dialog_description") }
    static var submissionCancel: String { text("studio_submission_cancel") }
    static var submissionCanceling: String { text("studio_submission_cancel_in_progress") }
    static var submissionCancelTitle: String { text("studio_submission_cancel_title") }
    static var submissionCancelDescription: String { text("studio_submission_cancel_description") }
    static var submissionDeleteTitle: String { text("studio_submission_delete_title") }
    static var submissionDeleteDescription: String { text("studio_submission_delete_description") }
    static var tutorialCompleting: String { text("studio_tutorial_completing") }
    static var tutorialOriginals: String { text("studio_tutorial_originals") }
    static var tutorialClose: String { text("studio_tutorial_close") }

    static func draftDescription(_ stage: CreationDraftSummary.Stage) -> String {
        switch stage {
        case .keyword: text("studio_progress_draft_description_keyword")
        case .generatingStorylines: text("studio_progress_draft_description_generating")
        case .storyline: text("studio_progress_draft_description_storyline")
        case .additionalInfo: text("studio_progress_draft_description_additional_info")
        case .general: text("studio_progress_draft_description_general")
        }
    }

    static func savedAt(_ value: String) -> String {
        String(format: text("studio_progress_saved_at_description"), value)
    }

    static func createdDate(_ value: String) -> String {
        String(format: text("studio_story_created_date_description"), value)
    }

    static func submittedAt(_ value: String) -> String {
        String(format: text("studio_submission_submitted_at"), value)
    }

    static func submissionStatus(_ status: StorySubmission.Status) -> String {
        switch status {
        case .pending: text("studio_submission_pending")
        case .rejected: text("studio_submission_rejected")
        case .failed: text("studio_submission_failed")
        }
    }

    static func submissionDescription(_ submission: StorySubmission) -> String {
        switch submission.status {
        case .pending:
            text("studio_submission_pending_description")
        case .rejected where submission.issueCount > 0:
            String(format: text("studio_submission_rejected_count"), submission.issueCount)
        case .rejected:
            text("studio_submission_rejected_description")
        case .failed where submission.hasImageError:
            text("studio_submission_failed_image")
        case .failed:
            text("studio_submission_failed_description")
        }
    }

    static func message(_ message: StudioMessage) -> String {
        switch message {
        case .draftLimit: draftLimit
        case .refreshFailed: StoryText.refreshFailed
        case .storyDeleted: text("studio_story_deleted")
        case .deleteFailed: text("studio_story_delete_failed")
        case .submissionCanceled: text("studio_submission_canceled")
        case .submissionCancelFailed: text("studio_submission_cancel_failed")
        case .completionFailed(.failed): completionFailed
        case .completionFailed(.contentRejected):
            DomainError.server(status: 422, code: "CONTENT_REJECTED", requestId: nil).userMessage
                ?? completionFailed
        }
    }

    /// 제작일입니다. 기기 시간대로 같은 날이면 방금 전, N분 전, N시간 전이고 그 밖은 서울 날짜입니다.
    static func createdLabel(_ date: Date, now: Date) -> String {
        let calendar = Calendar.current
        guard calendar.isDate(date, inSameDayAs: now) else { return SeoulDate.dayString(from: date) }
        let elapsed = now.timeIntervalSince(date)
        if elapsed < 60 { return text("studio_story_created_just_now") }
        if elapsed < 3600 { return String(format: text("studio_story_created_minutes"), Int(elapsed / 60)) }
        return String(format: text("studio_story_created_hours"), Int(elapsed / 3600))
    }

    /// 처음 임시 저장한 시각과 등록 요청 시각입니다. 서울 시각 `yyyy-MM-dd HH:mm`입니다.
    static func dateTime(_ date: Date) -> String {
        var style = Date.VerbatimFormatStyle(
            format:
                "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)",
            timeZone: TimeZone(identifier: "Asia/Seoul") ?? .current,
            calendar: Calendar(identifier: .gregorian)
        )
        style.locale = Locale(identifier: "en_US_POSIX")
        return date.formatted(style)
    }

    private static func text(_ key: String.LocalizationValue) -> String {
        String(localized: key, bundle: .module)
    }
}
