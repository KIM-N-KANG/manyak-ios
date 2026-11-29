import ManyakCommon

/// 채팅 상세 조회입니다. 진입, 확정과 실패 판정이 모두 이 결과를 기준으로 씁니다.
public protocol ChatDetailSource: Sendable {
    func chatDetail(id: String) async throws(CancellationError) -> DomainResult<ChatDetail>
}
