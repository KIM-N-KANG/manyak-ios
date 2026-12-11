import Foundation

extension ChatTranscript {
    /// 키보드가 움직이지 않을 때 바뀐 보이는 높이의 기록입니다.
    struct UnexplainedChange {
        let frame: ChatScrollFrame
        let at: Date
        let wasPinned: Bool
    }

    /// 스크롤마다 바뀌는 기록입니다. 화면을 다시 그리지 않도록 관찰하지 않는 상자에 둡니다.
    final class ScrollMemory {
        var frame: ChatScrollFrame?
        /// 진입 위치를 맞췄습니다. 그 뒤로는 사용자가 옮긴 위치를 끌어당기지 않습니다.
        var hasSettled = false
        /// 턴이 있는 방에 들어와 끝에 붙여 둔 동안입니다. 사용자가 움직이거나 새 턴을 보내면 풀립니다.
        var isPinnedToEnd = false
        /// 끝에 붙여 둔 동안 이번 배치가 끝나면 끝 위치를 다시 맞추려고 걸어 둔 작업입니다.
        var endAlignment: Task<Void, Never>?
        /// 보이는 높이가 바뀌면 앵커 항목을 다시 맨 위로 올립니다. 사용자가 움직이면 이번 앵커에서는 풀립니다.
        var followsAnchor = false
        /// 지금 붙인 생성입니다.
        var anchor: ChatTranscriptAnchor?
        /// 사용자가 대화를 끌기 시작해 스크롤이 아직 멈추지 않았습니다.
        var isInteracting = false
        /// 키보드가 이 시각까지 움직입니다.
        var keyboardMovingUntil = Date.distantPast
        /// 키보드가 움직이지 않을 때 바뀐 보이는 높이입니다. 바꾸기 전 순간, 바뀐 시각, 그때 끝에 붙여 두던 중이었는지입니다.
        var unexplainedChange: UnexplainedChange?

        var isKeyboardMoving: Bool { Date.now < keyboardMovingUntil }
        /// 초점을 받은 편집기의 턴입니다. 지연 목록이 다시 그린 편집기는 초점을 다시 가져가지 않습니다.
        var focusedEditor: Int64?
        /// 편집기에 초점이 있습니다. 아래 입력칸을 쓰는 동안은 편집기로 끌어가지 않습니다.
        var isEditorFocused = false
        /// 스크롤 영역 좌표로 잰 편집기 자리입니다. 이미 다 보이면 옮기지 않으려고 둡니다.
        var editorFrame: CGRect?
        /// 편집기를 닫은 시각입니다. 함께 내려가는 키보드에 대화를 끌어내리지 않습니다.
        var editorClosedAt = Date.distantPast
        /// 지금 열린 편집기 항목입니다. 늦게 도는 확인은 만들 때의 화면 값 대신 이 값으로 편집기가 아직 열렸는지 봅니다.
        var openEditor: String?
        /// 편집기를 보이게 맞추려고 걸어 둔 늦은 확인입니다. 새로 걸거나 편집기를 닫으면 취소합니다.
        var editorReveal: Task<Void, Never>?
    }
}
