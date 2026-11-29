import Foundation
import Observation

/// 기기에 남기는 스토리 최근 검색어입니다. 앱에 하나만 두고 검색 화면이 열릴 때마다 같은 목록을 봅니다.
///
/// 계정과 무관한 기기 기록이라 로그아웃과 계정 전환에도 지우지 않습니다(`UserScopedStore`가 아님). 저장은 기기 suite의
/// `recent_story_searches`에 최신순 문자열 배열로 둡니다. 값이 없거나 문자열 배열이 아니면 빈 목록으로 봅니다.
@MainActor
@Observable
public final class RecentStorySearches: RecentStorySearchAccess {
    /// 최신순 검색어입니다.
    public private(set) var terms: [String]

    @ObservationIgnored private let defaults: UserDefaults

    static let key = "recent_story_searches"
    static let limit = 10

    /// - Parameter defaults: 기기 suite(`UserDefaultsSuites.device`)입니다.
    public init(defaults: UserDefaults) {
        self.defaults = defaults
        terms = defaults.array(forKey: Self.key).flatMap { $0 as? [String] } ?? []
    }

    /// 앞뒤 공백을 뺀 검색어를 맨 앞에 둡니다. 같은 검색어는 맨 앞으로 옮기고 10개를 넘으면 오래된 것부터 버립니다.
    public func add(_ term: String) {
        let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        save(Array(([trimmed] + terms.filter { $0 != trimmed }).prefix(Self.limit)))
    }

    public func remove(_ term: String) {
        save(terms.filter { $0 != term })
    }

    public func clear() {
        terms = []
        defaults.removeObject(forKey: Self.key)
    }

    private func save(_ next: [String]) {
        terms = next
        defaults.set(next, forKey: Self.key)
    }
}
