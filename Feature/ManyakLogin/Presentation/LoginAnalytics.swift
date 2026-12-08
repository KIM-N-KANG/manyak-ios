import ManyakAnalytics
import ManyakCommon

extension AnalyticsEvent {
    static let loginViewed = AnalyticsEvent("client_login_viewed")

    static func loginProviderButtonClicked(_ provider: AuthProvider) -> AnalyticsEvent {
        AnalyticsEvent("client_login_\(provider.rawValue)Button_clicked")
    }

    /// 웹의 OAuth 콜백 오류와 같은 이벤트입니다. 앱에는 콜백 오류 값이 없어 `error_code`에 실패 종류를 싣습니다(Android와 같음).
    static func loginOauthErrorShown(_ error: DomainError, provider: AuthProvider) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_login_oauthError_shown",
            ["error_code": .string(error.analyticsErrorType), "provider": .string(provider.rawValue)]
        )
    }
}
