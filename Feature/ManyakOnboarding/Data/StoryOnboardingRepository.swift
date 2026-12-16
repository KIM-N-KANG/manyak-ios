import Foundation
import ManyakCommon

/// 기기에서 온보딩을 봤는지입니다. 온보딩은 로그인과 관계없이 기기마다 한 번만 보입니다.
///
/// 기기 suite에 두어 로그아웃과 탈퇴에도 남깁니다. 첫 잠금 해제 전에는 값이 비어 보이므로 세션 판정이 끝난 뒤에 읽습니다.
@MainActor
public final class StoryOnboardingRepository {
    /// 출시 뒤 바꾸면 이미 온보딩을 본 기기가 온보딩을 다시 봅니다.
    nonisolated static let seenKey = "story_onboarding_seen"

    private let defaults: UserDefaults

    public init(suites: UserDefaultsSuites) {
        defaults = suites.device
    }

    /// 온보딩을 아직 보지 않은 기기입니다.
    public var isPending: Bool {
        !defaults.bool(forKey: Self.seenKey)
    }

    /// 온보딩을 본 것으로 적습니다. 여러 번 불러도 같습니다.
    public func complete() {
        defaults.set(true, forKey: Self.seenKey)
    }
}
