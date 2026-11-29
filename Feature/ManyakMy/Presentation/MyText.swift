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
    static var creditBalanceLabel: String { String(localized: "my_credit_balance_label", bundle: .module) }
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
        }
    }

    static func linkButton(_ provider: AuthProvider) -> String {
        String(format: String(localized: "my_link_button", bundle: .module), providerName(provider))
    }
}
