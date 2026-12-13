/// 채팅방 위에 바인딩으로 띄우고 바깥을 누르거나 끌어내려 닫을 수 있는 시트입니다.
enum ChatRoomSheet: Equatable {
    case menu
    case history
    case settings(ChatSettingsSheet)

    /// 시스템이 시트를 닫았을 때 Store에 보내는 닫기입니다.
    var close: ChatRoomIntent {
        switch self {
        case .menu: .menu(.close)
        case .history: .menu(.closeHistory)
        case .settings: .settings(.close)
        }
    }
}

extension ChatRoomState {
    /// 채팅방 시트 가운데 하나가 떠 있습니다. 바깥을 눌러 닫은 시트는 닫히는 애니메이션이 끝나야 닫힘이 반영되고 그 사이
    /// 뒤의 버튼이 탭을 받으므로, 모델 버튼, 설정 버튼, 메뉴 버튼이 이 값으로 다른 시트를 겹쳐 열지 않습니다.
    var presentsSheet: Bool {
        menu.isPresented || menu.history != nil || settings.sheet != nil
    }

    func presents(_ sheet: ChatRoomSheet) -> Bool {
        switch sheet {
        case .menu: menu.isPresented
        case .history: menu.history != nil
        case .settings(let settingsSheet): settings.sheet == settingsSheet
        }
    }

    /// 닫혀 있던 시트가 열렸거나 설정 시트가 다른 시트로 바뀌었으면 회차를 올립니다.
    mutating func countSheetPresentation(since previous: ChatRoomState) {
        let opened =
            (menu.isPresented && !previous.menu.isPresented)
            || (menu.history != nil && previous.menu.history == nil)
            || (settings.sheet != nil && settings.sheet != previous.settings.sheet)
        if opened { sheetSerial += 1 }
    }
}

/// 시스템이 닫은 시트를 Store가 닫힘을 반영하기 전에도 닫힌 것으로 읽습니다.
///
/// 바깥을 누르면 시스템은 바인딩을 끄고 닫는 Intent는 대기열을 거쳐 반영됩니다. 그사이 응답 조각 같은 다른 Event로 화면을
/// 다시 그리면 시트가 아직 열린 상태로 읽혀 시스템이 시트를 다시 띄웁니다. 닫은 시트와 그때의 회차를 기억해 같은 회차 동안은
/// 닫힌 것으로 읽습니다. 닫힘이 반영되기 전에 다시 열어도 회차가 바뀌므로 그대로 엽니다.
struct ChatSheetDismissal {
    private var dismissed: (sheet: ChatRoomSheet, serial: Int)?

    func isPresented(_ sheet: ChatRoomSheet, in state: ChatRoomState) -> Bool {
        guard state.presents(sheet) else { return false }
        guard let dismissed else { return true }
        return dismissed.sheet != sheet || dismissed.serial != state.sheetSerial
    }

    mutating func dismiss(_ sheet: ChatRoomSheet, in state: ChatRoomState) {
        dismissed = (sheet, state.sheetSerial)
    }
}
