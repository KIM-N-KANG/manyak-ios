import ManyakCommon

/// 내 채팅 목록입니다. 순서는 서버의 최근 활동순입니다.
public protocol ChatListSource: Sendable {
    func myChats() async throws(CancellationError) -> DomainResult<[ChatSummary]>
}
