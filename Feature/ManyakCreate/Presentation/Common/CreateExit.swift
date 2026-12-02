import ManyakDesignSystem
import SwiftUI

/// 제작 화면을 떠나기 전 확인입니다. 남는 내용과 사라지는 내용에 따라 문구가 다릅니다.
public enum CreateExitWarning: Equatable, Sendable {
    /// 임시 저장한 적 없는 입력이 사라집니다.
    case unsavedInput
    /// 마지막 임시 저장 뒤에 바꾼 내용이 사라집니다.
    case unsavedChanges
    /// 저장본이나 진행 기록만 있어 제작 탭에서 이어 갑니다.
    case savedDraft
    /// 등록을 요청했고 그 뒤 고친 것이 없습니다.
    case submitted
    /// 등록을 요청한 뒤 고친 내용이 사라집니다.
    case editedSubmission
    /// 수정 화면에서 바꾼 내용이 사라집니다.
    case unsavedEdit
    /// 입력은 없지만 이미지 업로드나 쓰기 요청이 진행 중입니다.
    case writing

    var title: String {
        switch self {
        case .unsavedInput, .unsavedChanges: CreateText.text("create_unsaved_warning_title")
        case .savedDraft: CreateText.text("create_saved_exit_warning_title")
        case .submitted: CreateText.text("general_editor_exit_title")
        case .editedSubmission: CreateText.text("general_editor_exit_edited_submission_title")
        case .unsavedEdit: CreateText.text("general_editor_edit_exit_title")
        case .writing: CreateText.text("create_exit_warning_title")
        }
    }

    var message: String {
        switch self {
        case .unsavedInput: CreateText.text("create_unsaved_input_warning_description")
        case .unsavedChanges: CreateText.text("create_unsaved_warning_description")
        case .savedDraft: CreateText.text("create_saved_exit_warning_description")
        case .submitted: CreateText.text("general_editor_exit_submitted")
        case .editedSubmission: CreateText.text("general_editor_exit_edited_submission")
        case .unsavedEdit: CreateText.text("general_editor_edit_exit_description")
        case .writing: CreateText.text("create_exit_warning_description")
        }
    }

    var leaveLabel: String {
        switch self {
        case .unsavedInput, .unsavedChanges: CreateText.text("create_unsaved_warning_leave")
        case .savedDraft: CreateText.text("create_saved_exit_warning_leave")
        case .submitted, .editedSubmission, .unsavedEdit: CreateText.text("general_editor_exit_leave")
        case .writing: CreateText.text("create_exit_warning_leave")
        }
    }

    /// 나가면 무언가 사라지는지입니다. 저장본과 접수본은 제작 탭에 남습니다.
    var losesContent: Bool {
        switch self {
        case .savedDraft, .submitted: false
        case .unsavedInput, .unsavedChanges, .editedSubmission, .unsavedEdit, .writing: true
        }
    }
}

extension View {
    /// 헤더 닫기의 이탈 확인입니다. `warning`이 있으면 닫기가 확인을 띄우므로 가장자리 밀기를 끄고, 없으면 밀어서
    /// 한 화면 돌아가게 둡니다. `prompt`는 지금 띄운 확인입니다.
    func createExitConfirmation(
        warning: CreateExitWarning?,
        prompt: CreateExitWarning?,
        onDismiss: @escaping () -> Void,
        onLeave: @escaping () -> Void
    ) -> some View {
        // 닫히는 동안 `prompt`가 먼저 비어도 문구가 바뀌지 않게 지금 판정으로 채웁니다.
        let shown = prompt ?? warning ?? .savedDraft
        return
            manyakBlocksInteractivePop(warning != nil)
            .manyakConfirmationAlert(
                shown.title,
                isPresented: Binding(get: { prompt != nil }, set: { if !$0 { onDismiss() } }),
                message: shown.message,
                confirmLabel: shown.leaveLabel,
                isDestructive: shown.losesContent,
                onConfirm: onLeave
            )
    }
}

#if DEBUG
    /// 누르기 도구 없이 이탈 확인을 캡처하도록, 실행 인자 `-createExitPreview YES`면 미리보기 상태를 만든 뒤 닫기를 보냅니다.
    @MainActor
    func sendPreviewCloseIfRequested(_ close: () -> Void) async {
        guard UserDefaults.standard.bool(forKey: "createExitPreview") else { return }
        try? await Task.sleep(for: .seconds(1))
        close()
    }
#endif
