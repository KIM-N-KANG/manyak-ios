import ManyakAuth
import ManyakCommon
import ManyakNetwork
import Observation

/// 회원의 체험 사용량을 메모리에만 둡니다. 디스크에 저장하지 않고 로그아웃 정리에서 비웁니다.
///
/// 응답은 요청을 시작한 세션 세대가 아직 현재일 때만 씁니다. 종료 장벽이 닫힌 뒤에는 요청하지 않습니다.
@MainActor
@Observable
public final class TrialsRepository: TrialsAccess, UserScopedStore {
    public private(set) var trials: Trials?

    @ObservationIgnored private let client: AuthorizedHTTPClient
    @ObservationIgnored private let gate: SessionGate
    /// 요청마다 오르는 번호입니다.
    @ObservationIgnored private var issued: UInt64 = 0
    /// 이 번호 이하의 응답은 쓰지 않습니다. 더 나중에 보낸 요청의 응답을 썼거나 그 뒤 값을 비웠습니다.
    /// 세대 확인 뒤 메인 액터로 돌아오는 사이에 정리가 끼어들 수 있어 세대 확인만으로는 부족합니다.
    @ObservationIgnored private var floor: UInt64 = 0

    public init(client: AuthorizedHTTPClient, gate: SessionGate) {
        self.client = client
        self.gate = gate
    }

    public nonisolated var storeName: String {
        "credit-trials"
    }

    /// 회원 세션과 필수 동의가 준비될 때, 채팅 턴 완료와 스토리 완성 확정 뒤에 부릅니다.
    /// 실패해도 받아 둔 값을 지우지 않습니다.
    public func refresh() async throws(CancellationError) {
        guard let work = await gate.begin() else { return }
        issued &+= 1
        let request = issued
        let result = try await client.send(HTTPRequest(.get, "users/me/trials"), decoding: TrialsDTO.self)
        guard case .success(let dto) = result, await gate.commit(work, { true }) != nil, request > floor else { return }
        floor = request
        trials = dto.entity
    }

    public func clearUserData() async -> Bool {
        floor = issued
        trials = nil
        return true
    }
}
