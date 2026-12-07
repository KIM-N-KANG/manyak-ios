import ManyakAnalytics
import ManyakNavigation

extension AnalyticsEvent {
    static let creditChargeViewed = AnalyticsEvent("client_creditCharge_viewed")

    /// 앱은 출석 버튼이 충전 화면에 있어 웹의 `client_account_attendanceButton_clicked` 대신 이 이름을 씁니다.
    static let creditChargeAttendanceButtonClicked = AnalyticsEvent("client_creditCharge_attendanceButton_clicked")

    /// `tab` 값은 웹 충전 화면과 푸시 경로의 탭 값과 같습니다.
    static func creditChargeTabSelected(_ tab: CreditChargeTab) -> AnalyticsEvent {
        let value: AnalyticsValue
        switch tab {
        case .purchase: value = "purchase"
        case .freeCharge: value = "free"
        case .history: value = "history"
        }
        return AnalyticsEvent("client_creditCharge_tab_selected", ["tab": value])
    }
}
