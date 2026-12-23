import ManyakCommon

/// 차단 목록 화면이 보내는 요청입니다. 앱은 `BlockedAuthorAPI`를 넘기고 테스트는 대역을 넘깁니다.
protocol BlockedAuthorAccess: Sendable {
    func page(after cursor: String?) async throws(CancellationError) -> DomainResult<BlockedAuthorPage>
    func unblock(id: String) async throws(CancellationError) -> DomainResult<Void>
}
