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

    /// 본문 인물 이미지를 눌러 뷰어를 열었습니다. 장면 이미지는 보내지 않습니다.
    static func chatCharacterImageClicked(chatId: String) -> AnalyticsEvent {
        AnalyticsEvent("client_chat_characterImage_clicked", ["chat_id": .string(chatId)])
    }

    static func chatAddBlockButtonClicked(chatId: String, kind: ChatInputBlock.Kind) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_chat_addBlockButton_clicked",
            ["chat_id": .string(chatId), "block_type": .string(kind.analyticsName)]
        )
    }

    /// 칸을 실제로 지웠을 때 보냅니다. 쓴 내용이 있어 확인을 띄운 순간에는 보내지 않습니다.
    static func chatRemoveBlockButtonClicked(chatId: String, kind: ChatInputBlock.Kind) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_chat_removeBlockButton_clicked",
            ["chat_id": .string(chatId), "block_type": .string(kind.analyticsName)]
        )
    }

    static func chatSituationInsertButtonClicked(chatId: String) -> AnalyticsEvent {
        AnalyticsEvent("client_chat_situationInsertButton_clicked", ["chat_id": .string(chatId)])
    }
}

extension ChatInputBlock.Kind {
    fileprivate var analyticsName: String {
        switch self {
        case .situation: "situation"
        case .dialogue: "dialogue"
        }
    }
}
