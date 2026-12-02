import ManyakCommon

/// 내 채팅 목록입니다. 순서는 서버의 최근 활동순입니다.
public protocol ChatListSource: Sendable {
    func myChats() async throws(CancellationError) -> DomainResult<[ChatSummary]>
}

/// 목록에 보이는 활동(새 채팅, 턴 완료, 포크, 삭제)이 바뀌었다는 신호입니다. 무엇이 바뀌었는지는 싣지 않고 목록이 다시 읽습니다.
public protocol ChatListChangeObserving: Sendable {
    /// 부를 때마다 새 구독을 돌려줍니다. 구독을 끝내면 더 받지 않습니다.
    func changes() -> AsyncStream<Void>
}
