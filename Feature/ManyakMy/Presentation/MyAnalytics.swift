import ManyakAnalytics
import ManyakCommon

extension AnalyticsEvent {
    static let accountViewed = AnalyticsEvent("client_account_viewed")
    static let accountLoginButtonClicked = AnalyticsEvent("client_account_loginButton_clicked")
    static let accountCreditChargeButtonClicked = AnalyticsEvent("client_account_creditChargeButton_clicked")
    /// 종료 정리가 기기 ID를 바꾸기 전에 보내야 이전 회원의 행동으로 남습니다.
    static let accountLogoutButtonClicked = AnalyticsEvent("client_account_logoutButton_clicked")

    static func accountLinkAccountButtonClicked(_ provider: AuthProvider) -> AnalyticsEvent {
        AnalyticsEvent("client_account_linkAccountButton_clicked", ["provider": .string(provider.rawValue)])
    }

    static let withdrawalViewed = AnalyticsEvent("client_withdrawal_viewed")
    /// 서버가 탈퇴를 확인한 직후, 회원 식별자를 지우는 종료 정리 전에 보냅니다.
    static let withdrawalCompleted = AnalyticsEvent("client_withdrawal_completed")

    static let feedbackViewed = AnalyticsEvent("client_feedback_viewed")
    /// 입력한 본문과 이메일은 싣지 않습니다.
    static let feedbackFormSubmitted = AnalyticsEvent("client_feedback_form_submitted")

    static let profileEditViewed = AnalyticsEvent("client_profileEdit_viewed")

    /// 입력한 닉네임은 싣지 않고 무엇이 바뀌었는지만 싣습니다.
    static func profileEditCompleted(nicknameChanged: Bool, imageChanged: Bool) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_profileEdit_completed",
            ["nickname_changed": .bool(nicknameChanged), "image_changed": .bool(imageChanged)]
        )
    }

    static let personaListViewed = AnalyticsEvent("client_personaList_viewed")
    /// 10개 상한에 막혀도 누른 것을 기록합니다.
    static let personaListCreateButtonClicked = AnalyticsEvent("client_personaList_createButton_clicked")
    static let personaListPersonaDeleted = AnalyticsEvent("client_personaList_persona_deleted")
    static let personaCreateViewed = AnalyticsEvent("client_personaCreate_viewed")
    static let personaCreateFormSubmitted = AnalyticsEvent("client_personaCreate_form_submitted")
    static let personaCreateCompleted = AnalyticsEvent("client_personaCreate_completed")
    static let personaEditViewed = AnalyticsEvent("client_personaEdit_viewed")
    static let personaEditFormSubmitted = AnalyticsEvent("client_personaEdit_form_submitted")
    static let personaEditCompleted = AnalyticsEvent("client_personaEdit_completed")

    static let inviteViewed = AnalyticsEvent("client_invite_viewed")
    static let inviteCopyButtonClicked = AnalyticsEvent("client_invite_copyButton_clicked")
    static let inviteShareButtonClicked = AnalyticsEvent("client_invite_shareButton_clicked")
    static let inviteOnboardingShown = AnalyticsEvent("client_inviteOnboarding_shown")
    static let inviteOnboardingSkipped = AnalyticsEvent("client_inviteOnboarding_skipped")

    /// 입력한 코드는 싣지 않습니다.
    static func inviteCodeInputSubmitted(source: InviteRedeemSource) -> AnalyticsEvent {
        AnalyticsEvent("client_invite_codeInput_submitted", ["source": .string(source.rawValue)])
    }

    static func inviteCodeInputSucceeded(source: InviteRedeemSource) -> AnalyticsEvent {
        AnalyticsEvent("client_invite_codeInput_succeeded", ["source": .string(source.rawValue)])
    }

    static func inviteCodeInputFailed(source: InviteRedeemSource, errorType: String?) -> AnalyticsEvent {
        var properties: [String: AnalyticsValue] = ["source": .string(source.rawValue)]
        if let errorType {
            properties["error_type"] = .string(errorType)
        }
        return AnalyticsEvent("client_invite_codeInput_failed", properties)
    }
}

extension InviteRedeemFailure {
    /// 분석 기준의 `error_type`입니다. 빈 입력은 요청하지 않으므로 보내지 않습니다.
    var analyticsErrorType: String? {
        switch self {
        case .empty: nil
        case .notFound: "not_found"
        case .selfCode: "self_code"
        case .alreadyRedeemed: "already_redeemed"
        case .failed(.network): "network"
        case .failed: "server"
        }
    }
}
