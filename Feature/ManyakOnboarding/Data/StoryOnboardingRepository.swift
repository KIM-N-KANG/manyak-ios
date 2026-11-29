import Foundation
import ManyakCommon
import Observation

/// 신규 가입 온보딩의 대기 표시입니다. 신규 가입 토큰을 저장한 인증 작업이 `markPending()`을 부릅니다.
///
/// 표시는 회원 suite에 두어 완료 전에 앱이 꺼져도 다음 실행에서 온보딩으로 돌아옵니다. 이번 실행의 완료는 메모리에도
/// 두어, 완료 기록이 디스크에 반영되기 전에 화면이 다시 그려져도 채팅방에 있던 회원을 온보딩으로 되돌리지 않습니다.
@MainActor
@Observable
public final class StoryOnboardingRepository: SignupOnboardingWriter, UserScopedStore {
    /// 온보딩을 보일지입니다. 읽기 전에는 `nil`이고 회원 루트는 그동안 메인 셸을 그리지 않습니다.
    public private(set) var isPending: Bool?

    /// 출시 뒤 바꾸면 이미 가입하고 온보딩을 마치지 못한 회원이 온보딩으로 돌아오지 못합니다.
    nonisolated static let pendingKey = "story_onboarding_pending"

    @ObservationIgnored private let suites: UserDefaultsSuites
    @ObservationIgnored private var finishedThisRun = false

    public init(suites: UserDefaultsSuites) {
        self.suites = suites
    }

    public nonisolated var storeName: String {
        "story-onboarding"
    }

    /// 같은 실행에서 앞 회원이 온보딩을 마쳤어도 새 가입 회원은 온보딩을 봅니다.
    public func markPending() async {
        finishedThisRun = false
        suites.member.set(true, forKey: Self.pendingKey)
        isPending = true
    }

    /// 회원 suite의 표시를 읽습니다. 시작 판정이 이전 회원의 값을 지운 뒤에 읽어야 하므로 생성할 때 읽지 않고
    /// 회원 루트가 처음 보일 때 부릅니다.
    public func reload() {
        isPending = suites.member.bool(forKey: Self.pendingKey) && !finishedThisRun
    }

    /// 온보딩을 마쳤습니다. 메모리 완료를 먼저 남긴 뒤 표시를 지웁니다. 온보딩 중이 아니면 아무것도 하지 않고 `false`입니다.
    @discardableResult
    public func complete() -> Bool {
        guard isPending == true else { return false }
        finishedThisRun = true
        isPending = false
        suites.member.removeObject(forKey: Self.pendingKey)
        return true
    }

    /// 디스크의 표시는 회원 suite 정리가 지웁니다. 다음 회원 루트가 표시를 다시 읽도록 메모리를 비웁니다.
    public func clearUserData() async -> Bool {
        finishedThisRun = false
        isPending = nil
        return true
    }
}
