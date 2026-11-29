import ManyakCommon
import ManyakNetwork

/// 회원 탈퇴 요청입니다. 서버는 204로 탈퇴를 확인하고 남은 토큰을 바로 거절합니다.
public struct WithdrawalAPI: WithdrawalRequesting {
    private let client: AuthorizedHTTPClient

    public init(client: AuthorizedHTTPClient) {
        self.client = client
    }

    func withdraw() async throws(CancellationError) -> DomainResult<Void> {
        try await client.send(HTTPRequest(.delete, "users/me"))
    }
}
