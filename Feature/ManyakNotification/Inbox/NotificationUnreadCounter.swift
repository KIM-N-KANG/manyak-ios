import ManyakCommon
import Observation

/// 안 읽은 알림 수입니다. 헤더 종의 점과 알림함이 같은 인스턴스를 봅니다. 앱 조립 객체가 하나 둡니다.
///
/// 메인 셸이 처음 나타날 때, 하위 화면에서 탭 루트로 돌아올 때, 포그라운드 복귀 때와 앱이 앞에 있을 때 현재 회원의
/// 알림을 받았을 때 다시 읽습니다. 조회가 실패하면 0으로 둬 점을 끕니다.
@MainActor
@Observable
public final class NotificationUnreadCounter {
    public private(set) var count = UnreadCount.zero

    @ObservationIgnored private let api: any InboxRequesting
    @ObservationIgnored private var refreshing: Task<Void, Never>?
    @ObservationIgnored private var needsRefresh = false

    public convenience init(api: InboxAPI) {
        self.init(requests: api)
    }

    init(requests api: any InboxRequesting) {
        self.api = api
    }

    public var hasUnread: Bool {
        count.total > 0
    }

    /// 진행 중이면 끝난 뒤 한 번 더 읽어 그사이 바뀐 서버 값을 놓치지 않습니다.
    public func refresh() {
        guard refreshing == nil else {
            needsRefresh = true
            return
        }
        refreshing = Task {
            repeat {
                needsRefresh = false
                let result = try? await api.unreadCount()
                guard !Task.isCancelled else { return }
                if case .success(let value) = result {
                    count = value
                } else {
                    count = .zero
                }
            } while needsRefresh
            refreshing = nil
        }
    }

    /// 회원 화면이 사라졌습니다. 다음 회원 화면은 새로 읽습니다.
    public func reset() {
        refreshing?.cancel()
        refreshing = nil
        needsRefresh = false
        count = .zero
    }

    func set(_ value: UnreadCount) {
        count = value
    }
}
