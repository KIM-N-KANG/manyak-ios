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

extension AnalyticsEvent {
    /// 더보기로 카드 옵션 시트를 열었습니다. 길게 누른 컨텍스트 메뉴는 열림을 알 수 없어 보내지 않습니다.
    static func chatListOptionsOpened(chatId: String) -> AnalyticsEvent {
        AnalyticsEvent("client_chatList_chatOptions_opened", ["chat_id": .string(chatId)])
    }

    /// 카드 삭제가 성공했습니다. 이미 없는 채팅(404)도 성공입니다.
    static func chatListChatDeleted(chatId: String) -> AnalyticsEvent {
        AnalyticsEvent("client_chatList_chat_deleted", ["chat_id": .string(chatId)])
    }
}
