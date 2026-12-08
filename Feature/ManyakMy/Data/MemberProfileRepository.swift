import Foundation
import ManyakAuth
import ManyakCommon
import ManyakNetwork
import Observation
import Synchronization

/// 회원 정보의 기준 저장소입니다. 앱에 하나만 두고 마이, 충전 화면과 이프 부족 시트가 같은 값을 봅니다.
///
/// 마지막 응답을 회원 suite에 두어 다시 실행한 첫 표시에 씁니다. 캐시는 회원 세션에서 처음 다시 읽을 때 꺼내므로
/// 정리 뒤 남은 값이 다음 회원에게 보이지 않습니다. 응답은 요청을 시작한 세션 세대가 아직 현재일 때만 씁니다.
@MainActor
@Observable
public final class MemberProfileRepository: MemberCreditAccess, MemberProfileSource, UserScopedStore {
    public private(set) var profile: MemberProfile?
    /// 다시 읽는 요청이 하나라도 진행 중입니다. 받아 둔 프로필이 없을 때 연동 칩 자리에 골격을 둡니다.
    public private(set) var isRefreshing = false
    /// 마지막으로 시작한 다시 읽기가 실패했고 그 뒤 성공한 응답이 없습니다. 받아 둔 프로필이 없을 때 실패 자리를 둡니다.
    public private(set) var lastRefreshFailed = false

    public var memberCredit: MemberCredit? {
        profile?.memberCredit
    }

    /// 화면 표시로 인한 다시 읽기를 생략하는 간격입니다.
    static let displayRefreshInterval = Duration.seconds(5)
    /// 출시 뒤 바꾸면 이전 캐시를 읽지 못할 뿐 동작은 같습니다.
    nonisolated static let cacheKey = "my.member_profile"

    @ObservationIgnored private let client: AuthorizedHTTPClient
    @ObservationIgnored private let gate: SessionGate
    @ObservationIgnored private let suites: UserDefaultsSuites
    @ObservationIgnored private let clock: any AppClock
    /// 요청마다 오르는 번호입니다.
    @ObservationIgnored private var issued: UInt64 = 0
    /// 이 번호 이하의 응답은 메모리에 쓰지 않습니다. 더 나중에 보낸 요청의 응답을 썼거나 그 뒤 값을 비웠습니다.
    @ObservationIgnored private var floor: UInt64 = 0
    /// 회원 suite에 쓴 마지막 응답의 번호입니다. 디스크 쓰기는 세션 액터 안에서 하므로 따로 잠급니다.
    @ObservationIgnored private let written = WrittenRequest()
    @ObservationIgnored private var inFlight = 0 {
        didSet { isRefreshing = inFlight > 0 }
    }
    @ObservationIgnored private var lastSuccess: ContinuousClock.Instant?
    /// 정리한 횟수입니다. 캐시를 읽고 돌아오는 사이에 정리가 끼어들었는지 확인합니다.
    @ObservationIgnored private var clears: UInt64 = 0

    public init(client: AuthorizedHTTPClient, gate: SessionGate, suites: UserDefaultsSuites, clock: any AppClock) {
        self.client = client
        self.gate = gate
        self.suites = suites
        self.clock = clock
    }

    public nonisolated var storeName: String {
        "my-member-profile"
    }

    /// 서버에서 다시 읽습니다. 로그인, 저장 세션 시작, 연동, 출석과 초대 성공 뒤에 부릅니다.
    ///
    /// 실패해도 받아 둔 값을 유지합니다. 나중에 시작한 요청의 응답을 이미 썼으면 앞 요청의 늦은 응답은 쓰지 않고
    /// 지금 값을 돌려줍니다. 세션이 끝났으면 `unauthorized`입니다.
    @discardableResult
    public func refresh() async throws(CancellationError) -> DomainResult<MemberProfile> {
        // 세션 액터를 기다리기 전에 번호를 매겨야 먼저 부른 요청이 앞 번호를 받습니다.
        let request = nextRequest()
        let clearsAtStart = clears
        inFlight += 1
        defer { inFlight -= 1 }
        guard let work = await gate.begin() else { return .failure(.unauthorized) }
        if profile == nil {
            await restoreCache(work: work, clearsAtStart: clearsAtStart)
        }
        let result = try await client.send(HTTPRequest(.get, "auth/me"), decoding: MemberProfileDTO.self)
        switch result {
        case .success(let dto):
            return await adopt(dto, request: request, work: work)
        case .failure(let error):
            if request > floor {
                lastRefreshFailed = true
            }
            return .failure(error)
        }
    }

    /// 마이 탭 루트 표시처럼 화면이 보여서 다시 읽을 때 부릅니다. 직전 성공 뒤 5초 안이거나 이미 다시 읽는 중이면
    /// 요청하지 않고 `nil`입니다.
    @discardableResult
    public func refreshForDisplay() async throws(CancellationError) -> DomainResult<MemberProfile>? {
        guard inFlight == 0 else { return nil }
        if let lastSuccess, lastSuccess.duration(to: clock.continuousNow()) < Self.displayRefreshInterval {
            return nil
        }
        return try await refresh()
    }

    public func refreshMemberCredit() async throws(CancellationError) -> DomainResult<MemberCredit> {
        try await refresh().map(\.memberCredit)
    }

    /// 프로필을 저장합니다. 바뀐 필드만 보냅니다. 응답은 쓰기 뒤의 서버 값이라 그 전에 시작한 다시 읽기보다 앞섭니다.
    ///
    /// 409는 닉네임 중복, 400은 입력 거절로 서버 오류 그대로 돌려줍니다. 세션이 끝났으면 `unauthorized`입니다.
    public func saveProfile(
        nickname: String?,
        presetKey: String?
    ) async throws(CancellationError) -> DomainResult<MemberProfile> {
        guard let work = await gate.begin() else { return .failure(.unauthorized) }
        let request = HTTPRequest(
            .patch,
            "users/me",
            body: ProfileUpdateBody(nickname: nickname, profileImagePreset: presetKey)
        )
        switch try await client.send(request, decoding: MemberProfileDTO.self) {
        case .success(let dto):
            // 응답을 받은 뒤 번호를 매겨, 저장 전에 시작해 늦게 오는 다시 읽기의 응답이 저장 결과를 덮지 않게 합니다.
            return await adopt(dto, request: nextRequest(), work: work)
        case .failure(let error):
            return .failure(error)
        }
    }

    /// 프로필 이미지 프리셋 목록입니다. 회원 데이터가 아니라 저장하지 않습니다.
    public func presets() async throws(CancellationError) -> DomainResult<[ProfilePreset]> {
        try await client.send(HTTPRequest(.get, "profile-presets"), decoding: [ProfilePresetDTO].self)
            .map { $0.map(\.entity) }
    }

    public func clearUserData() async -> Bool {
        clears &+= 1
        floor = issued
        written.raise(to: issued)
        profile = nil
        lastSuccess = nil
        lastRefreshFailed = false
        return true
    }

    func nextRequest() -> UInt64 {
        issued &+= 1
        return issued
    }

    /// 응답을 회원 suite와 메모리에 씁니다. 프로필 수정 응답도 같은 경로로 씁니다.
    func adopt(
        _ dto: MemberProfileDTO,
        request: UInt64,
        work: SessionWork
    ) async -> DomainResult<MemberProfile> {
        let data = try? JSONEncoder().encode(dto)
        let suites = suites
        let written = written
        // 세대 확인과 디스크 쓰기를 세션 액터 안에서 함께 해야 종료가 회원 suite를 지운 뒤 늦은 응답이 다시 쓰지 않습니다.
        let committed = await gate.commit(work) {
            guard let data, written.claim(request) else { return }
            suites.member.set(data, forKey: Self.cacheKey)
        }
        guard committed != nil else { return .failure(.unauthorized) }
        guard request > floor else {
            return profile.map { .success($0) } ?? .failure(.unauthorized)
        }
        floor = request
        lastSuccess = clock.continuousNow()
        lastRefreshFailed = false
        let entity = dto.entity
        profile = entity
        return .success(entity)
    }

    /// 회원 suite의 마지막 응답을 꺼냅니다. 읽기는 세대 확인과 같은 격리 안에서 하고, 돌아오는 사이에 정리가
    /// 끝났으면 쓰지 않습니다. 정리 항목 사이 순서가 정해져 있지 않아 회원 suite가 아직 남아 있을 수 있습니다.
    private func restoreCache(work: SessionWork, clearsAtStart: UInt64) async {
        let suites = suites
        let cached = await gate.commit(work) { suites.member.data(forKey: Self.cacheKey) }
        guard
            clears == clearsAtStart, profile == nil,
            let data = cached ?? nil,
            let dto = try? JSONDecoder().decode(MemberProfileDTO.self, from: data)
        else { return }
        profile = dto.entity
    }
}

/// 회원 suite에 마지막으로 쓴 응답의 번호입니다. 앞 요청의 늦은 응답이 나중 응답 위에 쓰지 않게 합니다.
private final class WrittenRequest: Sendable {
    private let value = Mutex<UInt64>(0)

    /// `request`가 지금까지 쓴 번호보다 크면 그 번호로 올리고 `true`입니다.
    func claim(_ request: UInt64) -> Bool {
        value.withLock { written in
            guard request > written else { return false }
            written = request
            return true
        }
    }

    func raise(to request: UInt64) {
        value.withLock { $0 = max($0, request) }
    }
}

/// 마이 화면들이 회원 정보를 읽는 통로입니다. 앱은 `MemberProfileRepository` 하나를 넘기고 확인 화면은 대역을 넘깁니다.
@MainActor
protocol MemberProfileSource: AnyObject, Observable, Sendable {
    var profile: MemberProfile? { get }
    var isRefreshing: Bool { get }
    var lastRefreshFailed: Bool { get }
    func refresh() async throws(CancellationError) -> DomainResult<MemberProfile>
    func refreshForDisplay() async throws(CancellationError) -> DomainResult<MemberProfile>?
}
