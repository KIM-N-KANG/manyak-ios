import ManyakAnalytics
import ManyakNavigation

extension AnalyticsEvent {
    static let creditChargeViewed = AnalyticsEvent("client_creditCharge_viewed")

    /// 앱은 출석 버튼이 충전 화면에 있어 웹의 `client_account_attendanceButton_clicked` 대신 이 이름을 씁니다.
    static let creditChargeAttendanceButtonClicked = AnalyticsEvent("client_creditCharge_attendanceButton_clicked")

    static func creditChargeTabSelected(_ tab: CreditChargeTab) -> AnalyticsEvent {
        let value: AnalyticsValue =
            switch tab {
            case .freeCharge: "free"
            case .history: "history"
            }
        return AnalyticsEvent("client_creditCharge_tab_selected", ["tab": value])
    }
}
