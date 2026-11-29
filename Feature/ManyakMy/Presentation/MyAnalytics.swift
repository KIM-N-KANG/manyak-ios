import ManyakAnalytics

extension AnalyticsEvent {
    static let accountViewed = AnalyticsEvent("client_account_viewed")
    static let accountCreditChargeButtonClicked = AnalyticsEvent("client_account_creditChargeButton_clicked")
    /// 종료 정리가 기기 ID를 바꾸기 전에 보내야 이전 회원의 행동으로 남습니다.
    static let accountLogoutButtonClicked = AnalyticsEvent("client_account_logoutButton_clicked")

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
}
