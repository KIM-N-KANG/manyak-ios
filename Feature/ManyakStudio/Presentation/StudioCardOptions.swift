import ManyakCommon
import ManyakDesignSystem
import ManyakReport

/// 옵션을 여는 제작 카드입니다. 완성 요청 카드에는 옵션이 없습니다.
public enum StudioCard: Equatable, Sendable, Identifiable {
    case draft(CreationDraftSummary)
    case submission(StorySubmission)
    case story(StudioStory)

    public var id: String {
        switch self {
        case .draft(let draft): "draft/\(draft.id)"
        case .submission(let submission): "submission/\(submission.id)"
        case .story(let story): "story/\(story.id)"
        }
    }

    /// 옵션 시트 머리글의 종류 문구입니다.
    var kind: String {
        switch self {
        case .draft: StudioText.kindProgress
        case .submission: StudioText.submissionFallbackTitle
        case .story: StudioText.kindStory
        }
    }

    /// 옵션 시트 머리글의 제목입니다. 만들던 스토리는 Android처럼 늘 같은 문구입니다.
    var title: String {
        switch self {
        case .draft: StudioText.draftTitle
        case .submission(let submission):
            submission.title.isEmpty ? StudioText.submissionFallbackTitle : submission.title
        case .story(let story): story.title
        }
    }

    /// 검토 중 제출본은 지우기가 등록 취소입니다.
    var isPendingSubmission: Bool {
        if case .submission(let submission) = self { return submission.status == .pending }
        return false
    }

    /// 카드 종류와 상태별 항목입니다. 수정하기, 신고하기, 삭제 순이고 삭제는 맨 아래입니다.
    var options: [StudioCardOption] {
        switch self {
        case .draft: [.delete]
        case .submission(let submission): submission.status == .pending ? [.delete] : [.edit, .delete]
        case .story: [.edit, .report, .delete]
        }
    }

    func label(for option: StudioCardOption) -> String {
        switch option {
        case .edit: StudioText.editStory
        case .report: StoryReportLabels.action
        case .delete: isPendingSubmission ? StudioText.submissionCancel : StudioText.delete
        }
    }

    /// 어느 카드든 지우는 중에는 삭제를 비활성으로 둡니다. 한 번에 한 카드만 지웁니다.
    func sheetOptions(isDeleting: Bool) -> [ManyakOption<StudioCardOption>] {
        options.map { option in
            ManyakOption(
                option,
                label: label(for: option),
                icon: option.icon,
                isDestructive: option == .delete,
                isDisabled: option == .delete && isDeleting,
                group: option == .edit ? .standard : .caution
            )
        }
    }
}

/// 카드 옵션 시트와 밀어서 나오는 동작의 항목입니다.
public enum StudioCardOption: Hashable, Sendable {
    case edit
    case report
    /// 삭제하기, 검토 중 제출본은 등록 취소입니다.
    case delete

    var icon: ManyakIcon {
        switch self {
        case .edit: .edit
        case .report: .alertTriangle
        case .delete: .delete
        }
    }
}

/// 삭제 확인 알림창의 문구입니다.
struct StudioDeleteConfirmation {
    let title: String
    let message: String
    let confirmLabel: String

    init(_ card: StudioCard) {
        switch card {
        case .draft:
            title = StudioText.draftDeleteTitle
            message = StudioText.draftDeleteDescription
            confirmLabel = StudioText.delete
        case .submission(let submission) where submission.status == .pending:
            title = StudioText.submissionCancelTitle
            message = StudioText.submissionCancelDescription
            confirmLabel = StudioText.submissionCancel
        case .submission:
            title = StudioText.submissionDeleteTitle
            message = StudioText.submissionDeleteDescription
            confirmLabel = StudioText.delete
        case .story:
            title = StudioText.storyDeleteTitle
            message = StudioText.storyDeleteDescription
            confirmLabel = StudioText.delete
        }
    }
}
