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
}
