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

extension AnalyticsEvent {
    /// 새 턴을 여는 전송입니다. `input_mode`는 `block`, `plain`, 추천을 바로 보내면 `choice`입니다. 입력 원문은 싣지 않습니다.
    static func chatMessageInputSubmitted(chatId: String, turnNumber: Int, inputMode: String) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_chat_messageInput_submitted",
            ["chat_id": .string(chatId), "turn_number": .int(turnNumber), "input_mode": .string(inputMode)]
        )
    }

    static func chatChoiceOptionSelected(chatId: String, turnNumber: Int, position: Int) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_chat_choiceOption_selected",
            ["chat_id": .string(chatId), "turn_number": .int(turnNumber), "position": .int(position)]
        )
    }

    static func chatChoiceFillButtonClicked(chatId: String, turnNumber: Int, position: Int) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_chat_choiceFillButton_clicked",
            ["chat_id": .string(chatId), "turn_number": .int(turnNumber), "position": .int(position)]
        )
    }

    /// 실패 안내를 띄울 때만 보냅니다. 이어받았거나 저장된 턴을 확인한 경우와 화면 이탈은 보내지 않습니다.
    static func chatStreamErrorShown(chatId: String, turnNumber: Int) -> AnalyticsEvent {
        AnalyticsEvent("client_chat_streamError_shown", ["chat_id": .string(chatId), "turn_number": .int(turnNumber)])
    }

    /// 확인 창을 열기 전의 버튼 클릭입니다. 창을 닫거나 이프가 모자라도 셉니다. 턴 번호는 다시 만들 턴입니다.
    static func chatRegenerateButtonClicked(chatId: String, turnNumber: Int) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_chat_regenerateButton_clicked",
            ["chat_id": .string(chatId), "turn_number": .int(turnNumber)]
        )
    }

    /// 사용자 입력의 입력 수정 버튼입니다. 편집기를 여는 순간 보내고 확인, 성공과 취소는 따로 보내지 않습니다.
    static func chatEditButtonClicked(chatId: String, turnNumber: Int) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_chat_editButton_clicked",
            ["chat_id": .string(chatId), "turn_number": .int(turnNumber)]
        )
    }

    /// 여기서 새 채팅 버튼입니다. 턴 번호는 포크할 턴의 순번입니다. 확인과 성공은 따로 보내지 않습니다.
    static func chatForkButtonClicked(chatId: String, turnNumber: Int) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_chat_forkButton_clicked",
            ["chat_id": .string(chatId), "turn_number": .int(turnNumber)]
        )
    }

    /// 메뉴의 공유하기입니다. 턴 번호는 지금 확정 턴 수입니다.
    static func chatShareButtonClicked(chatId: String, turnNumber: Int) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_chat_shareButton_clicked",
            ["chat_id": .string(chatId), "turn_number": .int(turnNumber)]
        )
    }

    /// 채팅 턴의 이프 부족 시트입니다. 간편 제작도 같은 이름을 쓰고 `trigger`로 가릅니다.
    static var chatShortageShown: AnalyticsEvent {
        AnalyticsEvent("client_creditShortageDialog_shown", ["trigger": .string("chat_turn")])
    }

    static var chatShortageChargeClicked: AnalyticsEvent {
        AnalyticsEvent("client_creditShortageDialog_chargeButton_clicked", ["trigger": .string("chat_turn")])
    }

    static var chatShortageAttendanceClicked: AnalyticsEvent {
        AnalyticsEvent("client_creditShortageDialog_attendanceButton_clicked", ["trigger": .string("chat_turn")])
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
