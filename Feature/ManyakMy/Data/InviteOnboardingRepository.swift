import Foundation
import ManyakCommon
import Observation

/// 가입 뒤 초대 코드 안내의 대기 표시입니다. 신규 가입 토큰을 저장한 인증 작업이 `markPending()`을 부릅니다.
///
/// 표시는 회원 suite에 두고 가입한 실행 여부는 메모리에 둡니다. 가입한 실행에서는 안내하지 않고 다음 실행부터
/// 안내합니다. 닫으면 표시를 지우고 이번 실행의 닫힘을 메모리에 둡니다. UserDefaults는 쓰기 결과를 돌려주지 않아
/// 기록 실패 상태를 두지 않습니다. 디스크에 남지 않았으면 다음 실행에서 다시 안내하고 등록 자격은 그대로입니다.
@MainActor
@Observable
public final class InviteOnboardingRepository: SignupOnboardingWriter, UserScopedStore {
    /// 지금 실행에서 안내할지입니다. 회원과 필수 동의가 준비된 뒤 `reload()`로 읽습니다.
    public private(set) var isPending = false

    /// 출시 뒤 바꾸면 이미 가입하고 안내를 보지 못한 회원이 안내를 받지 못합니다.
    nonisolated static let pendingKey = "my.invite_onboarding_pending"

    @ObservationIgnored private let suites: UserDefaultsSuites
    @ObservationIgnored private var signedUpThisRun = false
    @ObservationIgnored private var closedThisRun = false

    public init(suites: UserDefaultsSuites) {
        self.suites = suites
    }

    public nonisolated var storeName: String {
        "my-invite-onboarding"
    }

    /// 가입한 실행을 먼저 기록한 뒤 디스크에 씁니다. 순서가 바뀌면 같은 실행에서 안내가 보일 수 있습니다.
    public func markPending() async {
        signedUpThisRun = true
        suites.member.set(true, forKey: Self.pendingKey)
        reload()
    }

    /// 회원 suite의 표시를 다시 읽습니다. 앱 시작의 회원 확인과 필수 동의가 끝난 뒤 부릅니다.
    /// 시작 판정이 이전 회원의 값을 지운 뒤에 읽어야 하므로 생성할 때 읽지 않습니다.
    public func reload() {
        isPending = suites.member.bool(forKey: Self.pendingKey) && !signedUpThisRun && !closedThisRun
    }

    /// 안내를 닫았습니다. 등록 성공과 건너뛰기 모두 부릅니다. 이번 실행에서는 다시 보이지 않습니다.
    public func acknowledge() {
        closedThisRun = true
        suites.member.removeObject(forKey: Self.pendingKey)
        isPending = false
    }

    public func clearUserData() async -> Bool {
        signedUpThisRun = false
        closedThisRun = false
        isPending = false
        return true
    }
}
