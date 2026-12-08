import ManyakCommon

/// 탈퇴 화면이 보내는 요청입니다. 앱은 `WithdrawalAPI`를 넘기고 테스트는 대역을 넘깁니다.
protocol WithdrawalRequesting: Sendable {
    func withdraw() async throws(CancellationError) -> DomainResult<Void>
}
