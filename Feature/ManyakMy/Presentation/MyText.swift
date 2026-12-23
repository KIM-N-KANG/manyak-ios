import Foundation
import ManyakCommon

/// 마이 화면들이 함께 쓰는 문구입니다. 문장은 Android 앱과 같습니다.
enum MyText {
    static var sectionPersona: String { String(localized: "my_section_persona", bundle: .module) }
    static var personaManage: String { String(localized: "my_persona_manage", bundle: .module) }
    static var sectionEvent: String { String(localized: "my_section_event", bundle: .module) }
    static var invite: String { String(localized: "my_invite", bundle: .module) }
    static var sectionNotification: String { String(localized: "my_section_notification", bundle: .module) }
    static var notificationSettings: String { String(localized: "my_notification_settings", bundle: .module) }
    static var notices: String { String(localized: "my_notices", bundle: .module) }
    static var noticeNewBadge: String { String(localized: "my_notice_new_badge", bundle: .module) }
    static var sectionEtc: String { String(localized: "my_section_etc", bundle: .module) }
    static var feedback: String { String(localized: "my_feedback", bundle: .module) }
    static var openSourceLicense: String { String(localized: "my_open_source_license", bundle: .module) }
    static var appVersion: String { String(localized: "my_app_version", bundle: .module) }
    static var appVersionUnknown: String { String(localized: "my_app_version_unknown", bundle: .module) }
    static var sectionAccount: String { String(localized: "my_section_account", bundle: .module) }
    static var logout: String { String(localized: "my_logout", bundle: .module) }
    static var withdrawal: String { String(localized: "my_withdrawal", bundle: .module) }
    static var profileEditAction: String { String(localized: "my_profile_edit_action", bundle: .module) }
    static var profileLoadFailed: String { String(localized: "my_profile_load_failed", bundle: .module) }
    static var retry: String { String(localized: "my_retry", bundle: .module) }
    static var guest: String { String(localized: "my_guest", bundle: .module) }
    static var login: String { String(localized: "my_login", bundle: .module) }
    static var creditCharge: String { String(localized: "my_credit_charge", bundle: .module) }

    static var back: String { String(localized: "my_back", bundle: .module) }
    static var profileEditTitle: String { String(localized: "profile_edit_header", bundle: .module) }
    static var profileImageButton: String { String(localized: "profile_edit_image_button", bundle: .module) }
    static var nickname: String { String(localized: "profile_edit_nickname", bundle: .module) }
    static var nicknameHint: String { String(localized: "profile_edit_nickname_hint", bundle: .module) }
    static var nicknameTooShort: String { String(localized: "profile_edit_error_too_short", bundle: .module) }
    static var nicknameInvalidCharacter: String {
        String(localized: "profile_edit_error_invalid_character", bundle: .module)
    }
    static var nicknameTaken: String { String(localized: "profile_edit_error_taken", bundle: .module) }
    static var nicknameRejected: String { String(localized: "profile_edit_error_rejected", bundle: .module) }
    static var profileEditSubmit: String { String(localized: "profile_edit_submit", bundle: .module) }
    static var profileEditSubmitting: String { String(localized: "profile_edit_submitting", bundle: .module) }
    static var profileEditSaved: String { String(localized: "profile_edit_saved", bundle: .module) }
    static var profileEditSaveFailed: String { String(localized: "profile_edit_save_failed", bundle: .module) }
    static var profileEditExitTitle: String { String(localized: "profile_edit_exit_title", bundle: .module) }
    static var profileEditExitDescription: String {
        String(localized: "profile_edit_exit_description", bundle: .module)
    }
    static var profileEditExitLeave: String { String(localized: "profile_edit_exit_leave", bundle: .module) }
    static var presetSheetTitle: String { String(localized: "profile_preset_sheet_title", bundle: .module) }
    static var presetLoadFailed: String { String(localized: "profile_preset_load_failed", bundle: .module) }

    static func counter(_ count: Int, _ limit: Int) -> String {
        String(format: String(localized: "input_counter", bundle: .module), count, limit)
    }

    /// 값을 모를 때 수치 자리를 채우는 표시입니다. 대체 금액이 아닙니다.
    static let amountPlaceholder = "000"

    static func inviteReward(_ amount: String) -> String {
        String(format: String(localized: "my_invite_reward", bundle: .module), amount)
    }

    static func providerName(_ provider: AuthProvider) -> String {
        switch provider {
        case .google: String(localized: "my_provider_google", bundle: .module)
        case .kakao: String(localized: "my_provider_kakao", bundle: .module)
        case .apple: String(localized: "my_provider_apple", bundle: .module)
        }
    }

    static func linkButton(_ provider: AuthProvider) -> String {
        String(format: String(localized: "my_link_button", bundle: .module), providerName(provider))
    }

    static var personaCreateHeader: String { String(localized: "persona_create_header", bundle: .module) }
    static var personaCreateTitle: String { String(localized: "persona_create_title", bundle: .module) }
    static var personaCreateDescription: String { String(localized: "persona_create_description", bundle: .module) }
    static var personaCreateSubmit: String { String(localized: "persona_create_submit", bundle: .module) }
    static var personaCreateSubmitting: String { String(localized: "persona_create_submitting", bundle: .module) }
    static var personaEditHeader: String { String(localized: "persona_edit_header", bundle: .module) }
    static var personaEditDescription: String { String(localized: "persona_edit_description", bundle: .module) }
    static var personaEditSubmit: String { String(localized: "persona_edit_submit", bundle: .module) }
    static var personaEditSubmitting: String { String(localized: "persona_edit_submitting", bundle: .module) }
    static var personaNotFound: String { String(localized: "persona_not_found", bundle: .module) }
    static var personaBasicInfo: String { String(localized: "persona_basic_info", bundle: .module) }
    static var personaName: String { String(localized: "persona_name", bundle: .module) }
    static var personaNamePlaceholder: String { String(localized: "persona_name_placeholder", bundle: .module) }
    static var personaGender: String { String(localized: "persona_gender", bundle: .module) }
    static var personaBasicInfoHint: String { String(localized: "persona_basic_info_hint", bundle: .module) }
    static var personaFeature: String { String(localized: "persona_feature", bundle: .module) }
    static var personaFeaturePlaceholder: String { String(localized: "persona_feature_placeholder", bundle: .module) }
    static var personaFeatureHint: String { String(localized: "persona_feature_hint", bundle: .module) }
    static var personaErrorName: String { String(localized: "persona_error_name", bundle: .module) }
    static var personaErrorGender: String { String(localized: "persona_error_gender", bundle: .module) }
    static var personaErrorFeature: String { String(localized: "persona_error_feature", bundle: .module) }
    static var personaCreated: String { String(localized: "persona_created", bundle: .module) }
    static var personaCreateFailed: String { String(localized: "persona_create_failed", bundle: .module) }
    static var personaUpdated: String { String(localized: "persona_updated", bundle: .module) }
    static var personaUpdateFailed: String { String(localized: "persona_update_failed", bundle: .module) }
    static var personaDeleted: String { String(localized: "persona_deleted", bundle: .module) }
    static var personaDeleteFailed: String { String(localized: "persona_delete_failed", bundle: .module) }
    static var personaListEmpty: String { String(localized: "persona_list_empty", bundle: .module) }
    static var personaListLoadFailed: String { String(localized: "persona_list_load_failed", bundle: .module) }
    static var personaListLoading: String { String(localized: "persona_list_loading", bundle: .module) }
    static var personaAdd: String { String(localized: "persona_add", bundle: .module) }
    static var personaEditAction: String { String(localized: "persona_edit_action", bundle: .module) }
    static var personaOptionsKind: String { String(localized: "persona_options_kind", bundle: .module) }
    static var personaDeleteAction: String { String(localized: "persona_delete_action", bundle: .module) }
    static var personaDeleteTitle: String { String(localized: "persona_delete_title", bundle: .module) }
    static var personaDeleteDescription: String { String(localized: "persona_delete_description", bundle: .module) }
    static var personaLimitReached: String { String(localized: "persona_limit_reached", bundle: .module) }

    static func personaOptions(_ name: String) -> String {
        String(format: String(localized: "persona_options", bundle: .module), name)
    }

    static func genderName(_ gender: PersonaGender) -> String {
        switch gender {
        case .male: String(localized: "persona_gender_male", bundle: .module)
        case .female: String(localized: "persona_gender_female", bundle: .module)
        }
    }

    static var inviteCodeCopied: String { String(localized: "invite_code_copied", bundle: .module) }
    static var inviteCodeLabel: String { String(localized: "invite_code_label", bundle: .module) }
    static var inviteCodeLoadFailed: String { String(localized: "invite_code_load_failed", bundle: .module) }
    static var inviteCodePlaceholder: String { String(localized: "invite_code_placeholder", bundle: .module) }
    static var inviteCopyCode: String { String(localized: "invite_copy_code", bundle: .module) }
    static var inviteGuideTitle: String { String(localized: "invite_guide_title", bundle: .module) }
    static var inviteMyCode: String { String(localized: "invite_my_code", bundle: .module) }
    static var inviteOnboardingDescription: String {
        String(localized: "invite_onboarding_description", bundle: .module)
    }
    static var inviteOnboardingSkip: String { String(localized: "invite_onboarding_skip", bundle: .module) }
    static var inviteOnboardingSubmit: String { String(localized: "invite_onboarding_submit", bundle: .module) }
    static var inviteOnboardingSubmitting: String {
        String(localized: "invite_onboarding_submitting", bundle: .module)
    }
    static var inviteRedeemSubmit: String { String(localized: "invite_redeem_submit", bundle: .module) }
    static var inviteRedeemSubmitting: String { String(localized: "invite_redeem_submitting", bundle: .module) }
    static var inviteRedeemTitle: String { String(localized: "invite_redeem_title", bundle: .module) }
    static var inviteShare: String { String(localized: "invite_share", bundle: .module) }
    static var inviteTitle: String { String(localized: "invite_title", bundle: .module) }

    static var inviteGuideLines: [String] {
        [
            String(localized: "invite_guide_line_1", bundle: .module),
            String(localized: "invite_guide_line_2", bundle: .module),
            String(localized: "invite_guide_line_3", bundle: .module),
            String(localized: "invite_guide_line_4", bundle: .module),
        ]
    }

    static func inviteDescription(_ amount: String) -> String {
        String(format: String(localized: "invite_description", bundle: .module), amount)
    }

    static func inviteOnboardingTitle(_ amount: String) -> String {
        String(format: String(localized: "invite_onboarding_title", bundle: .module), amount)
    }

    static func inviteRedeemed(_ amount: String) -> String {
        String(format: String(localized: "invite_code_redeemed", bundle: .module), amount)
    }

    static func inviteMonthlyReward(_ count: Int, _ limit: Int) -> String {
        String(format: String(localized: "invite_monthly_reward", bundle: .module), count, limit)
    }

    static func inviteShareSubject(_ amount: String) -> String {
        String(format: String(localized: "invite_share_subject", bundle: .module), amount)
    }

    static func inviteShareMessage(_ amount: String, code: String, url: String) -> String {
        String(format: String(localized: "invite_share_message", bundle: .module), amount, code, url)
    }

    static func inviteRedeemFailure(_ failure: InviteRedeemFailure) -> String {
        switch failure {
        case .empty: String(localized: "invite_code_error_empty", bundle: .module)
        case .notFound: String(localized: "invite_code_error_not_found", bundle: .module)
        case .selfCode: String(localized: "invite_code_error_self", bundle: .module)
        case .alreadyRedeemed: String(localized: "invite_code_error_already_redeemed", bundle: .module)
        case .failed: String(localized: "invite_code_error_failed", bundle: .module)
        }
    }

    static var linkAlreadyLinked: String { String(localized: "my_link_already_linked", bundle: .module) }
    static var linkConfirmAction: String { String(localized: "my_link_confirm_action", bundle: .module) }
    static var linkConfirmIrreversible: String { String(localized: "my_link_confirm_irreversible", bundle: .module) }
    static var linkFailed: String { String(localized: "my_link_failed", bundle: .module) }
    static var linkOtherUserTitle: String { String(localized: "my_link_other_user_title", bundle: .module) }
    static var linkOtherUserMessage: String {
        String(localized: "my_link_other_user_reason", bundle: .module) + "\n"
            + String(localized: "my_link_other_user_action_guide", bundle: .module)
    }
    static var confirm: String { String(localized: "common_confirm", bundle: .module) }

    static func linkConfirmTitle(_ target: AuthProvider) -> String {
        String(format: String(localized: "my_link_confirm_title", bundle: .module), providerName(target))
    }

    /// 같은 계정 이용 혜택, 현재 제공자 재인증 뒤 대상 연동 순서, 해제 불가를 차례로 둡니다.
    static func linkConfirmMessage(current: AuthProvider, target: AuthProvider) -> String {
        [
            String(
                format: String(localized: "my_link_confirm_benefit", bundle: .module),
                providerName(current),
                providerName(target)
            ),
            String(
                format: String(localized: "my_link_confirm_reauth", bundle: .module),
                providerName(current),
                providerName(target)
            ),
            linkConfirmIrreversible,
        ]
        .joined(separator: "\n")
    }

    static func linkSucceeded(_ target: AuthProvider) -> String {
        String(format: String(localized: "my_link_succeeded", bundle: .module), providerName(target))
    }

    static var withdrawalTitle: String { String(localized: "withdrawal_title", bundle: .module) }
    static var withdrawalDescription: String { String(localized: "withdrawal_description", bundle: .module) }
    static var withdrawalSubmit: String { String(localized: "withdrawal_submit", bundle: .module) }
    static var withdrawalSubmitting: String { String(localized: "withdrawal_submitting", bundle: .module) }
    static var withdrawalFailed: String { String(localized: "withdrawal_failed", bundle: .module) }

    static func withdrawalConfirmation(_ item: WithdrawalConfirmation) -> (title: String, detail: String) {
        switch item {
        case .credit:
            (
                String(localized: "withdrawal_confirm_credit", bundle: .module),
                String(localized: "withdrawal_confirm_credit_description", bundle: .module)
            )
        case .library:
            (
                String(localized: "withdrawal_confirm_library", bundle: .module),
                String(localized: "withdrawal_confirm_library_description", bundle: .module)
            )
        case .published:
            (
                String(localized: "withdrawal_confirm_published", bundle: .module),
                String(localized: "withdrawal_confirm_published_description", bundle: .module)
            )
        case .socialLogin:
            (
                String(localized: "withdrawal_confirm_social_login", bundle: .module),
                String(localized: "withdrawal_confirm_social_login_description", bundle: .module)
            )
        }
    }

    static var sectionDisplay: String { String(localized: "my_section_display", bundle: .module) }
    static var theme: String { String(localized: "my_theme", bundle: .module) }

    static func themeMode(_ mode: ThemeMode) -> String {
        switch mode {
        case .system: String(localized: "my_theme_system", bundle: .module)
        case .light: String(localized: "my_theme_light", bundle: .module)
        case .dark: String(localized: "my_theme_dark", bundle: .module)
        }
    }

    static var feedbackBodyLabel: String { String(localized: "feedback_body_label", bundle: .module) }
    static var feedbackBodyPlaceholder: String { String(localized: "feedback_body_placeholder", bundle: .module) }
    static var feedbackDescription: String { String(localized: "feedback_description", bundle: .module) }
    static var feedbackEmailDescription: String { String(localized: "feedback_email_description", bundle: .module) }
    static var feedbackEmailLabel: String { String(localized: "feedback_email_label", bundle: .module) }
    static var feedbackEmailPlaceholder: String { String(localized: "feedback_email_placeholder", bundle: .module) }
    static var feedbackErrorEmail: String { String(localized: "feedback_error_email", bundle: .module) }
    static var feedbackErrorEmpty: String { String(localized: "feedback_error_empty", bundle: .module) }
    static var feedbackSubmit: String { String(localized: "feedback_submit", bundle: .module) }
    static var feedbackSubmitFailed: String { String(localized: "feedback_submit_failed", bundle: .module) }
    static var feedbackSubmitted: String { String(localized: "feedback_submitted", bundle: .module) }
    static var feedbackSubmitting: String { String(localized: "feedback_submitting", bundle: .module) }
    static var feedbackTitle: String { String(localized: "feedback_title", bundle: .module) }

    static var openSourceDescription: String { String(localized: "open_source_description", bundle: .module) }
    static var openSourceExpand: String { String(localized: "open_source_license_expand", bundle: .module) }
    static var openSourceOtherLicense: String { String(localized: "open_source_other_license", bundle: .module) }

    static var blockedAuthors: String { String(localized: "blocked_authors_title", bundle: .module) }
    static var blockedAuthorsEmpty: String { String(localized: "blocked_authors_empty", bundle: .module) }
    static var blockedAuthorsLoading: String { String(localized: "blocked_authors_loading", bundle: .module) }
    static var blockedAuthorsLoadFailed: String { String(localized: "blocked_authors_load_failed", bundle: .module) }
    static var unblock: String { String(localized: "blocked_authors_unblock", bundle: .module) }
    static var unblocked: String { String(localized: "blocked_authors_unblocked", bundle: .module) }
    static var unblockFailed: String { String(localized: "blocked_authors_unblock_failed", bundle: .module) }

    static func unblockAccessibility(_ nickname: String) -> String {
        String(format: String(localized: "blocked_authors_unblock_accessibility", bundle: .module), nickname)
    }
}
