import Foundation
import ManyakCommon
import Observation

/// 마이 공지사항 메뉴의 "새 공지" 배지입니다. 메인 셸 수명 동안 앱 조립 객체가 하나 둡니다.
///
/// 첫 페이지(서버 기본 20건)와 기기 읽음 기록으로 판정합니다. 읽은 ID가 바뀌면 조회 없이 다시 계산하고,
/// 조회가 실패하면 배지를 끕니다.
@MainActor
@Observable
public final class NoticeUnreadChecker {
    @ObservationIgnored private let api: any NoticeReading
    @ObservationIgnored private let record: NoticeReadRecord
    @ObservationIgnored private let clock: any AppClock
    @ObservationIgnored private var refreshing: Task<Void, Never>?
    private var notices: [NoticeSummary] = []

    public convenience init(api: NoticeAPI, record: NoticeReadRecord, clock: any AppClock) {
        self.init(reading: api, record: record, clock: clock)
    }

    init(reading api: any NoticeReading, record: NoticeReadRecord, clock: any AppClock) {
        self.api = api
        self.record = record
        self.clock = clock
    }

    public var hasUnread: Bool {
        let readIds = Set(record.readIds)
        let now = clock.now()
        return notices.contains { $0.isUnread(readIds: readIds, now: now) }
    }

    /// 메인 셸이 처음 나타날 때, 하위 화면에서 탭 루트로 돌아올 때와 포그라운드 복귀 때 부릅니다.
    /// 같은 조회가 진행 중이면 새로 시작하지 않습니다.
    public func refresh() {
        guard refreshing == nil else { return }
        refreshing = Task {
            let result = try? await api.page(after: nil)
            // 셸이 사라져 취소된 조회는 다음 셸의 조회와 결과를 건드리지 않습니다.
            guard !Task.isCancelled else { return }
            if case .success(let page) = result {
                notices = page.items
            } else {
                notices = []
            }
            refreshing = nil
        }
    }

    /// 회원 화면이 사라졌습니다. 다음 회원 화면은 새로 읽습니다.
    public func reset() {
        refreshing?.cancel()
        refreshing = nil
        notices = []
    }
}
