import Foundation
import Observation

/// 기기의 공지 읽음 기록입니다. 최근에 읽은 순서의 ID 100개를 기기 suite에 둡니다.
///
/// 회원 귀속이 아니라 로그아웃과 계정 전환에도 남고 정리 배열에 참여하지 않습니다. 쓰기 실패는 조용히 넘어가
/// 다음에 점이 다시 보일 수 있습니다. 회원 알림의 서버 읽음과는 다른 저장소입니다.
@MainActor
@Observable
public final class NoticeReadRecord {
    public private(set) var readIds: [String]

    /// 출시 뒤 바꾸면 읽은 기록을 잃어 지난 공지가 다시 새 공지로 보입니다.
    nonisolated static let key = "notice.read_ids"
    static let limit = 100

    @ObservationIgnored private let defaults: UserDefaults

    public init(defaults: UserDefaults) {
        self.defaults = defaults
        readIds = defaults.stringArray(forKey: Self.key) ?? []
    }

    /// 상세를 성공적으로 받았을 때만 부릅니다. 이미 있으면 맨 앞으로 옮기고 넘치면 오래된 것부터 지웁니다.
    public func markRead(_ id: String) {
        var ids = readIds.filter { $0 != id }
        ids.insert(id, at: 0)
        readIds = Array(ids.prefix(Self.limit))
        defaults.set(readIds, forKey: Self.key)
    }
}
