import Foundation

// UserDefaults는 문서상 여러 스레드에서 써도 안전하지만 SDK가 Sendable로 표시하지 않습니다.
// 이 타입은 생성 뒤 바뀌지 않는 참조만 들고 있습니다.

/// 기기 귀속 값과 회원 귀속 값을 나눠 담는 UserDefaults 두 개입니다.
///
/// 기기 suite는 로그아웃에도 남고 회원 suite는 로그아웃 정리에서 통째로 지웁니다.
/// 토큰과 동의 대기 코드 같은 비밀값, 로그아웃 정리가 끝날 때까지 필요한 값은 두 suite 모두에 두지 않습니다.
public struct UserDefaultsSuites: @unchecked Sendable {
    /// 출시 뒤에는 바꾸지 않습니다. 바꾸면 이전 값을 읽지 못합니다.
    public static let deviceSuiteName = "app.manyak.device"
    public static let memberSuiteName = "app.manyak.member"

    public let device: UserDefaults
    public let member: UserDefaults
    /// 등록 배열에 넣는 회원 suite 정리 항목입니다.
    public let memberCleanup: any UserScopedStore

    /// suite 이름이 앱 번들 ID와 같으면 열 수 없어 `nil`입니다. 테스트는 다른 이름을 넘깁니다.
    public init?(deviceSuiteName: String = deviceSuiteName, memberSuiteName: String = memberSuiteName) {
        guard
            let device = UserDefaults(suiteName: deviceSuiteName),
            let member = UserDefaults(suiteName: memberSuiteName)
        else { return nil }
        self.device = device
        self.member = member
        memberCleanup = MemberSuiteCleanup(defaults: member, suiteName: memberSuiteName)
    }
}

// UserDefaultsSuites와 같은 이유입니다.
struct MemberSuiteCleanup: UserScopedStore, @unchecked Sendable {
    let defaults: UserDefaults
    let suiteName: String

    var storeName: String { "member_suite" }

    func clearUserData() async -> Bool {
        defaults.removePersistentDomain(forName: suiteName)
        // 삭제는 결과를 돌려주지 않으므로 남은 키가 없는지 다시 읽어 판정합니다.
        return defaults.persistentDomain(forName: suiteName)?.isEmpty ?? true
    }
}
