import ManyakCommon

/// 어댑터가 이벤트마다 판단하는 카탈로그 값입니다. 개별 이벤트의 이름과 프로퍼티는 보내는 기능이 가집니다.
enum AnalyticsCatalog {
    /// 크래시 리포트 행동 기록에 이름을 남기는 P0 앱 이벤트입니다. 분석 기준의 MVP 우선순위 표와 같아야 합니다.
    static let p0EventNames: Set<String> = [
        "client_storyList_viewed",
        "client_storyList_createButton_clicked",
        "client_storyCreate_viewed",
        "client_storyCreate_step_viewed",
        "client_storyCreate_storyGeneration_requested",
        "client_storyCreate_storylineOption_selected",
        "client_storyCreate_selectedTagsButton_clicked",
        "client_storyCreate_completed",
        "client_storyDetail_viewed",
        "client_storyDetail_chatStartButton_clicked",
        "client_chat_viewed",
        "client_chat_messageInput_submitted",
        "client_creditShortageDialog_shown",
        "client_login_oauthError_shown",
        "client_feedback_viewed",
        "client_feedback_form_submitted",
        "client_report_submitted",
        "client_storyOnboarding_viewed",
        "client_storyOnboarding_chatStartButton_clicked",
        "client_storyOnboarding_createButton_clicked",
        "client_storyOnboarding_completed",
        "client_invite_codeInput_succeeded",
        "client_creditCharge_attendanceButton_clicked",
        "client_withdrawal_completed",
    ]
}

extension DomainError {
    /// 분석 기준이 `DomainError` 종류로 정한 이벤트의 `error_type` 값입니다.
    /// Swift case 이름이나 타입 설명은 바뀔 수 있어 고정 문자열로 보냅니다.
    public var analyticsErrorType: String {
        switch self {
        case .network: "Network"
        case .serialization: "Serialization"
        case .server: "Server"
        case .unauthorized: "Unauthorized"
        case .accountSuspended: "AccountSuspended"
        case .providerCancelled: "ProviderCancelled"
        case .providerFailed: "ProviderFailed"
        case .providerNotConfigured: "ProviderNotConfigured"
        case .unknown: "Unknown"
        }
    }
}
