import Foundation

/// 채팅방 문구입니다. Android `feature/chat`의 문자열과 같은 키와 문장입니다.
enum ChatText {
    static var aiNotice: String { String(localized: "chat_room_ai_notice", bundle: .module) }
    static var menu: String { String(localized: "chat_room_menu", bundle: .module) }
    static var deletedStory: String { String(localized: "chat_list_deleted_story", bundle: .module) }
    static var loadError: String { String(localized: "chat_room_load_error", bundle: .module) }
    static var scrollToBottom: String { String(localized: "chat_room_scroll_to_bottom", bundle: .module) }

    static func modelOpen(_ name: String) -> String {
        String(format: String(localized: "chat_model_open", bundle: .module), name)
    }

    static func endingBadge(_ name: String) -> String {
        String(format: String(localized: "chat_room_ending_badge", bundle: .module), name)
    }

    static var addSituation: String { String(localized: "chat_composer_add_situation", bundle: .module) }
    static var addDialogue: String { String(localized: "chat_composer_add_dialogue", bundle: .module) }
    static var situationLabel: String { String(localized: "chat_composer_situation_label", bundle: .module) }
    static var dialogueLabel: String { String(localized: "chat_composer_dialogue_label", bundle: .module) }
    static var situationPlaceholder: String {
        String(localized: "chat_composer_situation_placeholder", bundle: .module)
    }
    static var dialoguePlaceholder: String {
        String(localized: "chat_composer_dialogue_placeholder", bundle: .module)
    }
    static var plainPlaceholder: String { String(localized: "chat_composer_plain_placeholder", bundle: .module) }
    static var removeBlock: String { String(localized: "chat_composer_remove_block", bundle: .module) }
    static var removeBlockTitle: String { String(localized: "chat_composer_remove_block_title", bundle: .module) }
    static var removeBlockDescription: String {
        String(localized: "chat_composer_remove_block_description", bundle: .module)
    }
    static var removeBlockConfirm: String { String(localized: "chat_composer_remove_block_confirm", bundle: .module) }
    static var inputLocked: String { String(localized: "chat_composer_locked_streaming", bundle: .module) }
    static var send: String { String(localized: "chat_composer_send", bundle: .module) }
    static var sendRandom: String { String(localized: "chat_composer_send_random", bundle: .module) }
    static var receiving: String { String(localized: "chat_composer_streaming", bundle: .module) }

    static var writing: String { String(localized: "chat_room_writing", bundle: .module) }
    static var writingStatus: String { String(localized: "chat_room_writing_status", bundle: .module) }
    static var sceneStatus: String { String(localized: "chat_room_scene_status", bundle: .module) }
    /// 실시간 이미지 대기 중 4초마다 바뀌는 문구입니다. Android `chat_room_scene_phrases` 배열과 같은 순서입니다.
    static var scenePhrases: [String] {
        [
            String(localized: "chat_room_scene_phrase_1", bundle: .module),
            String(localized: "chat_room_scene_phrase_2", bundle: .module),
            String(localized: "chat_room_scene_phrase_3", bundle: .module),
            String(localized: "chat_room_scene_phrase_4", bundle: .module),
        ]
    }
    static var streamError: String { String(localized: "chat_room_stream_error", bundle: .module) }
    static var choicesError: String { String(localized: "chat_room_choices_error", bundle: .module) }
    static var choicesLoading: String { String(localized: "chat_room_choices_loading", bundle: .module) }
    static var suggestionFill: String { String(localized: "chat_room_suggestion_fill", bundle: .module) }
    static var fillConfirmTitle: String { String(localized: "chat_room_fill_confirm_title", bundle: .module) }
    static var fillConfirmDescription: String {
        String(localized: "chat_room_fill_confirm_description", bundle: .module)
    }
    static var fillConfirm: String { String(localized: "chat_room_fill_confirm_confirm", bundle: .module) }
    static var retry: String { String(localized: "common_retry", bundle: .module) }
    static var regenerate: String { String(localized: "chat_room_regenerate", bundle: .module) }
    static var regenerateConfirmTitle: String {
        String(localized: "chat_room_regenerate_confirm_title", bundle: .module)
    }
    static var responseReplaced: String { String(localized: "chat_room_response_replaced", bundle: .module) }
    static var regenerateConfirm: String {
        String(localized: "chat_room_regenerate_confirm_confirm", bundle: .module)
    }
    static var edit: String { String(localized: "chat_room_edit", bundle: .module) }
    static var editField: String { String(localized: "chat_room_edit_field", bundle: .module) }
    static var editCancel: String { String(localized: "chat_room_edit_cancel", bundle: .module) }
    static var editSubmit: String { String(localized: "chat_room_edit_submit", bundle: .module) }
    static var editConfirmTitle: String { String(localized: "chat_room_edit_confirm_title", bundle: .module) }
    static var editConfirm: String { String(localized: "chat_room_edit_confirm_confirm", bundle: .module) }

    /// 고친 턴 뒤에 이어진 턴이 사라진다는 안내입니다.
    static func editLaterTurns(_ count: Int) -> String {
        String(format: String(localized: "chat_room_edit_confirm_later_turns", bundle: .module), count)
    }
    static var fork: String { String(localized: "chat_room_fork", bundle: .module) }
    static var forkConfirmTitle: String { String(localized: "chat_room_fork_confirm_title", bundle: .module) }
    static var forkConfirmDescription: String {
        String(localized: "chat_room_fork_confirm_description", bundle: .module)
    }
    static var forkConfirm: String { String(localized: "chat_room_fork_confirm_confirm", bundle: .module) }
    static var forkFailed: String { String(localized: "chat_room_fork_failed", bundle: .module) }

    // MARK: 메뉴

    /// 메뉴 잔액 카드의 버튼입니다. 버튼은 짧은 문구라 VoiceOver에는 creditHistory, creditCharge를 읽힙니다.
    static var creditHistoryButton: String {
        String(localized: "chat_room_menu_credit_history_button", bundle: .module)
    }
    static var creditChargeButton: String {
        String(localized: "chat_room_menu_credit_charge_button", bundle: .module)
    }
    static var creditHistory: String { String(localized: "chat_room_menu_credit_history", bundle: .module) }
    static var creditCharge: String { String(localized: "chat_room_menu_credit_charge", bundle: .module) }
    static var creditHistoryRefresh: String {
        String(localized: "chat_room_menu_credit_history_refresh", bundle: .module)
    }
    static var creditHistoryRefreshing: String {
        String(localized: "chat_room_menu_credit_history_refreshing", bundle: .module)
    }
    static var newChat: String { String(localized: "chat_room_new_chat", bundle: .module) }
    /// 채팅 메뉴와 채팅 카드 옵션 시트에서 새 채팅, 공유를 담는 묶음의 제목입니다.
    static var optionsGroupChat: String { String(localized: "chat_options_group_chat", bundle: .module) }
    static var newChatFailed: String { String(localized: "chat_room_new_chat_failed", bundle: .module) }
    static var share: String { String(localized: "chat_room_share", bundle: .module) }
    static var shareFailed: String { String(localized: "chat_room_share_failed", bundle: .module) }
    static var delete: String { String(localized: "chat_room_delete", bundle: .module) }
    static var deleteTitle: String { String(localized: "chat_room_delete_dialog_title", bundle: .module) }
    static var deleteDescription: String {
        String(localized: "chat_room_delete_dialog_description", bundle: .module)
    }
    static var deleteFailed: String { String(localized: "chat_room_delete_failed", bundle: .module) }
    static var deleted: String { String(localized: "chat_room_deleted", bundle: .module) }
    static var deleting: String { String(localized: "chat_room_deleting", bundle: .module) }

    /// 공유 시트에 넘기는 안내 문장과 링크입니다. 턴이 없으면 이야기 소개, 있으면 턴 수를 담습니다.
    static func shareMessage(storyTitle: String, turnCount: Int, link: String) -> String {
        if turnCount == 0 {
            return String(
                format: String(localized: "chat_room_share_message_prologue", bundle: .module),
                storyTitle,
                link
            )
        }
        return String(
            format: String(localized: "chat_room_share_message", bundle: .module),
            storyTitle,
            turnCount,
            link
        )
    }

    // MARK: 채팅 응답과 채팅 설정

    static var responseTitle: String { String(localized: "chat_model_title", bundle: .module) }
    static var modelGroup: String { String(localized: "chat_model_group", bundle: .module) }
    static var responseLengthGroup: String { String(localized: "chat_response_length_group", bundle: .module) }
    static var longResponse: String { String(localized: "chat_response_long", bundle: .module) }
    static var longResponseDescription: String {
        String(localized: "chat_response_long_description", bundle: .module)
    }
    static var modelChangeFailed: String { String(localized: "chat_model_change_failed", bundle: .module) }
    static var longResponseChangeFailed: String {
        String(localized: "chat_response_long_change_failed", bundle: .module)
    }

    /// 앱이 아는 모델만 설명이 있습니다. 모르는 코드는 설명 없이 보입니다.
    static func modelDescription(code: String) -> String? {
        switch code {
        case "LITE": String(localized: "chat_model_lite_description", bundle: .module)
        case "AURORA": String(localized: "chat_model_aurora_description", bundle: .module)
        default: nil
        }
    }

    static var settingsTitle: String { String(localized: "chat_settings_title", bundle: .module) }
    static var settingsOpen: String { String(localized: "chat_settings_open", bundle: .module) }
    static var featuresGroup: String { String(localized: "chat_settings_group_features", bundle: .module) }
    static var inputModeGroup: String { String(localized: "chat_settings_group_input_mode", bundle: .module) }
    static var realtimeImage: String { String(localized: "chat_settings_realtime_image", bundle: .module) }
    static var realtimeImageDescription: String {
        String(localized: "chat_settings_realtime_image_description", bundle: .module)
    }
    static var realtimeImageNotice: String {
        String(localized: "chat_settings_realtime_image_notice", bundle: .module)
    }
    static var realtimeImageNoticeMessage: String {
        String(localized: "chat_settings_realtime_image_notice_message", bundle: .module)
    }
    static var choicesSetting: String { String(localized: "chat_settings_choices", bundle: .module) }
    static var choicesSettingDescription: String {
        String(localized: "chat_settings_choices_description", bundle: .module)
    }
    static var blockInput: String { String(localized: "chat_settings_block_input", bundle: .module) }
    static var blockInputDescription: String {
        String(localized: "chat_settings_block_input_description", bundle: .module)
    }
    static var imageGuideTitle: String { String(localized: "chat_realtime_image_nudge_title", bundle: .module) }
    static var imageGuideDescription: String {
        String(localized: "chat_realtime_image_nudge_description", bundle: .module)
    }
    static var imageGuideConfirm: String { String(localized: "chat_realtime_image_nudge_confirm", bundle: .module) }

    // MARK: 처음 사용 안내

    static var suggestionHintTitle: String { String(localized: "chat_room_suggestion_hint_title", bundle: .module) }
    /// 추천 안내의 둘째 줄입니다. `%@` 자리에 채우기 버튼 아이콘을 넣습니다.
    static var suggestionHintAction: String { String(localized: "chat_room_suggestion_hint_action", bundle: .module) }
    static var tourLabel: String { String(localized: "chat_tour_label", bundle: .module) }
    static var tourSkip: String { String(localized: "chat_tour_skip", bundle: .module) }
    static var tourNext: String { String(localized: "chat_tour_next", bundle: .module) }
    static var tourDone: String { String(localized: "chat_tour_done", bundle: .module) }

    static func tourTitle(_ step: ChatTourStep) -> String {
        switch step {
        case .addBlocks: String(localized: "chat_tour_add_blocks_title", bundle: .module)
        case .addEmphasis: String(localized: "chat_tour_add_emphasis_title", bundle: .module)
        case .settings: String(localized: "chat_tour_settings_title", bundle: .module)
        case .randomSend: String(localized: "chat_tour_random_send_title", bundle: .module)
        }
    }

    static func tourDescription(_ step: ChatTourStep) -> String {
        switch step {
        case .addBlocks: String(localized: "chat_tour_add_blocks_description", bundle: .module)
        case .addEmphasis: String(localized: "chat_tour_add_emphasis_description", bundle: .module)
        case .settings: String(localized: "chat_tour_settings_description", bundle: .module)
        case .randomSend: String(localized: "chat_tour_random_send_description", bundle: .module)
        }
    }

    // MARK: 비용

    static var costOpen: String { String(localized: "chat_turn_cost_info_open", bundle: .module) }
    static var costTitle: String { String(localized: "chat_turn_cost_info_title", bundle: .module) }
    static var costTurn: String { String(localized: "chat_turn_cost_info_turn", bundle: .module) }
    static var costTotal: String { String(localized: "chat_turn_cost_info_total", bundle: .module) }
    static var trialUnlimited: String { String(localized: "chat_turn_cost_info_trial_unlimited", bundle: .module) }

    static func credits(_ amount: String) -> String {
        String(format: String(localized: "chat_composer_turn_credit_cost", bundle: .module), amount)
    }

    static func modelWithLongResponse(_ name: String) -> String {
        String(format: String(localized: "chat_turn_cost_info_model_long_response", bundle: .module), name)
    }

    static func trialRemaining(_ count: Int) -> String {
        String(format: String(localized: "chat_turn_cost_info_trial_remaining", bundle: .module), count)
    }
}
