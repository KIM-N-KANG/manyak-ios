/// 입력 영역의 조작입니다. 글자 입력과 칸 변경은 `reduce`에서 반영하고 생성 중에는 바꾸지 않습니다.
public enum ChatComposerIntent: Sendable {
    case editBlock(id: Int, text: String)
    /// 일반 입력의 글자입니다. 상황 추가로 강조를 감싼 결과도 이것으로 보냅니다.
    case editPlain(String)
    case addBlock(ChatInputBlock.Kind)
    /// 일반 입력의 상황 추가를 눌렀습니다. 감싼 글자는 화면이 `editPlain`으로 보냅니다.
    case situationInserted
    /// 칸의 삭제 버튼입니다. 비어 있으면 바로 지우고 쓴 내용이 있으면 확인합니다.
    case removeBlock(id: Int)
    /// 삭제 확인입니다. 확인창이 닫히며 보내는 취소와 순서가 바뀌어도 되도록 대상을 싣습니다.
    case confirmBlockRemoval(id: Int)
    case cancelBlockRemoval
    /// 생성 중에 잠긴 입력을 눌렀습니다.
    case lockedInputTapped
}

public enum ChatComposerEvent: Sendable {
    case blockEdited(id: Int, text: String)
    case plainEdited(String)
    case blockAdded(ChatInputBlock.Kind)
    case blockRemoved(id: Int)
    case blockRemovalRequested(id: Int?)
}
