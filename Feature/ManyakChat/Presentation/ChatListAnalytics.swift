import ManyakAnalytics

extension AnalyticsEvent {
    /// 채팅 목록 Store가 처음 보일 때 한 번 보냅니다.
    static let chatListViewed = AnalyticsEvent("client_chatList_viewed")

    /// 카드가 처음 보일 때 카드마다 한 번 보냅니다. 위치는 0부터입니다.
    static func chatListCardImpressed(chatId: String, position: Int) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_chatList_chatCard_impressed",
            ["chat_id": .string(chatId), "position": .int(position)]
        )
    }

    static func chatListCardClicked(chatId: String, position: Int) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_chatList_chatCard_clicked",
            ["chat_id": .string(chatId), "position": .int(position)]
        )
    }

    /// 골격을 깐 조회가 실패해 오류 화면을 냈습니다. 조용한 조회와 당겨 새로고침의 실패는 보내지 않습니다.
    static let chatListLoadErrorShown = AnalyticsEvent("client_chatList_loadError_shown")
}
