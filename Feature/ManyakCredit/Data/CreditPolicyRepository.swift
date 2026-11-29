import ManyakCommon
import ManyakNetwork
import Observation

/// 앱 수명 동안 정책을 한 곳에 둡니다. 앱 시작 때 한 번 읽고 화면마다 다시 요청하지 않습니다.
///
/// 인증이 필요 없는 공개 조회라 로그아웃에도 값을 유지합니다.
@MainActor
@Observable
public final class CreditPolicyRepository: CreditPolicyAccess {
    public private(set) var policy: CreditPolicy?

    @ObservationIgnored private let client: HTTPClient

    public init(client: HTTPClient) {
        self.client = client
    }

    /// 실패해도 받아 둔 값을 지우지 않습니다. 낡은 값이 임의 금액보다 낫습니다.
    @discardableResult
    public func refresh() async throws(CancellationError) -> DomainResult<CreditPolicy> {
        let result = try await client.send(HTTPRequest(.get, "credits/policies"), decoding: CreditPolicyDTO.self)
            .map(\.entity)
        if case .success(let policy) = result {
            self.policy = policy
        }
        return result
    }
}
