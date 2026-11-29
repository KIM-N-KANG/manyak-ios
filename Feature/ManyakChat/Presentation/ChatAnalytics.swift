import ManyakAnalytics

extension AnalyticsEvent {
    /// 채팅방 진입입니다. 같은 방 위에 쌓인 화면에서 돌아올 때는 다시 보내지 않습니다.
    static func chatViewed(chatId: String) -> AnalyticsEvent {
        AnalyticsEvent("client_chat_viewed", ["chat_id": .string(chatId)])
    }

    static func chatLoadErrorShown(chatId: String) -> AnalyticsEvent {
        AnalyticsEvent("client_chat_loadError_shown", ["chat_id": .string(chatId)])
    }

    static func chatRetryButtonClicked(chatId: String) -> AnalyticsEvent {
        AnalyticsEvent("client_chat_retryButton_clicked", ["chat_id": .string(chatId)])
    }
}
