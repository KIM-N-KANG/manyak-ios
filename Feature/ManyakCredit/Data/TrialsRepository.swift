import ManyakCommon
import ManyakNetwork
import Observation

/// 회원의 체험 사용량을 메모리에만 둡니다. 디스크에 저장하지 않고 로그아웃 정리에서 비웁니다.
@MainActor
@Observable
public final class TrialsRepository: TrialsAccess, UserScopedStore {
    public private(set) var trials: Trials?

    @ObservationIgnored private let client: AuthorizedHTTPClient
    /// 요청을 시작하거나 값을 비울 때마다 오릅니다. 응답은 자기 번호가 아직 마지막일 때만 씁니다.
    /// 그래서 정리 뒤에 도착한 이전 회원의 응답과 나중 요청보다 늦게 온 앞 요청의 응답을 버립니다.
    @ObservationIgnored private var latestRequest: UInt64 = 0

    public init(client: AuthorizedHTTPClient) {
        self.client = client
    }

    public nonisolated var storeName: String {
        "credit-trials"
    }

    /// 회원 세션과 필수 동의가 준비될 때, 채팅 턴 완료와 스토리 완성 확정 뒤에 부릅니다.
    /// 실패해도 받아 둔 값을 지우지 않습니다.
    public func refresh() async throws(CancellationError) {
        latestRequest &+= 1
        let request = latestRequest
        let result = try await client.send(HTTPRequest(.get, "users/me/trials"), decoding: TrialsDTO.self)
        guard request == latestRequest, case .success(let dto) = result else { return }
        trials = dto.entity
    }

    public func clearUserData() async -> Bool {
        latestRequest &+= 1
        trials = nil
        return true
    }
}
