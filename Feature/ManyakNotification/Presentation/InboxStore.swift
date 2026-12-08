import Foundation
import ManyakAnalytics
import ManyakCommon
import Observation

public enum InboxIntent: Sendable {
    /// 화면이 보였습니다. 처음에는 소식 첫 페이지를 읽습니다.
    case appeared
    /// 분류 탭을 골랐습니다. 처음 고른 분류만 첫 페이지를 읽습니다.
    case select(NotificationCategory)
    case retry
    case reachEnd
    case retryMore
    case pullToRefresh
    case open(InboxNotification)
    /// 행을 밀어 읽음으로 바꿉니다. 이동하지 않고 여는 것과 같은 한 건 읽음만 보냅니다.
    case markRead(InboxNotification)
    case readAll
}

public enum InboxEvent: Sendable {
    case selected(NotificationCategory)
    case firstPageStarted(NotificationCategory)
    case firstPageLoaded(NotificationCategory, InboxPage)
    case firstPageFailed(NotificationCategory)
    case morePageStarted(NotificationCategory)
    case morePageLoaded(NotificationCategory, InboxPage)
    case morePageFailed(NotificationCategory)
    case pullToRefreshStarted(NotificationCategory)
    case pullToRefreshFinished
    case markedRead(String)
    case allMarkedRead(at: Date)
    case readAllSucceeded
    case readAllFailed(restoring: InboxState.Snapshot)
    case unreadChanged(UnreadCount)
}

public enum InboxEffect: Equatable, Sendable {
    case navigate(InboxDestination)
    case readAllFailed
    case refreshFailed
}

public enum InboxPageLoad: Equatable, Sendable {
    case idle
    case loading
    case failed
    case loaded
}

public struct InboxPageState: Equatable, Sendable {
    var load = InboxPageLoad.idle
    var items: [InboxNotification] = []
    var nextCursor: String?
    var isLoadingMore = false
    var loadMoreFailed = false
}

public struct InboxState: Equatable, Sendable {
    /// 모두 읽음 실패 때 되돌릴 읽음 표시와 수입니다. 그사이 받은 목록은 그대로 둡니다.
    public struct Snapshot: Equatable, Sendable {
        let unreadIds: Set<String>
        let allReadAt: Date?
        let unread: UnreadCount
    }

    var category = NotificationCategory.news
    var pages: [NotificationCategory: InboxPageState] = [.news: InboxPageState(), .activity: InboxPageState()]
    /// 이 화면에서 읽음으로 바꾼 알림입니다. 읽음 요청 전에 시작한 조회의 응답이 늦게 와도 읽음을 되돌리지 않습니다.
    var readIds: Set<String> = []
    /// 모두 읽음 요청이 끝나기 전에 누른 시각입니다. 그 전에 만들어진 알림은 늦게 온 조회 응답에서도 읽음으로 둡니다.
    /// 요청이 끝나면 비웁니다. 그 뒤에 시작한 조회는 서버가 읽음을 반영한 값입니다.
    var allReadAt: Date?
    var unread = UnreadCount.zero
    var isReadingAll = false
    var finishedPullToRefreshes = 0

    func page(_ category: NotificationCategory) -> InboxPageState {
        pages[category] ?? InboxPageState()
    }

    var canReadAll: Bool {
        unread.total > 0 && !isReadingAll
    }
}

/// 회원 알림함의 Store입니다. 분류별 목록과 커서, 선택 분류와 스크롤은 알림함이 탭 스택에 있는 동안만 유지합니다.
///
/// 한 건 읽음은 결과와 관계없이 이동하고 실패해도 되돌리지 않습니다. 모두 읽음은 실패하면 두 분류 목록과 수를 되돌립니다.
@MainActor
public final class InboxStore: MviStore<InboxIntent, InboxEvent, InboxState, InboxEffect> {
    private enum Work: Hashable {
        case page(NotificationCategory)
        case unread
        case readAll
    }

    private let api: any InboxRequesting
    private let counter: NotificationUnreadCounter
    private let analytics: any AnalyticsTracking
    private let clock: any AppClock
    private var openingIds: Set<String> = []
    private var hasAppeared = false

    public convenience init(
        api: InboxAPI,
        counter: NotificationUnreadCounter,
        analytics: any AnalyticsTracking,
        clock: any AppClock
    ) {
        self.init(requests: api, counter: counter, analytics: analytics, clock: clock)
    }

    init(
        requests api: any InboxRequesting,
        counter: NotificationUnreadCounter,
        analytics: any AnalyticsTracking,
        clock: any AppClock
    ) {
        self.api = api
        self.counter = counter
        self.analytics = analytics
        self.clock = clock
        super.init(initialState: InboxState(unread: counter.count))
    }

    public override func handle(_ intent: InboxIntent) async {
        switch intent {
        case .appeared:
            guard !hasAppeared else { return }
            hasAppeared = true
            observeUnread()
            loadFirstPage(.news)
        case .select(let category):
            dispatch(.selected(category))
            await awaitDispatchedEvents()
            if state.page(category).load == .idle { loadFirstPage(category) }
        case .retry:
            await awaitDispatchedEvents()
            loadFirstPage(state.category)
        case .reachEnd, .retryMore:
            await awaitDispatchedEvents()
            let category = state.category
            let page = state.page(category)
            let allowed = intent.isRetryMore ? page.loadMoreFailed : !page.loadMoreFailed
            guard page.load == .loaded, page.nextCursor != nil, allowed, !isRunning(Work.page(category)) else { return }
            loadMore(category, after: page.nextCursor)
        case .pullToRefresh:
            await awaitDispatchedEvents()
            refresh(state.category)
        case .open(let notification):
            await awaitDispatchedEvents()
            open(notification)
        case .markRead(let notification):
            await awaitDispatchedEvents()
            markRead(notification)
        case .readAll:
            await awaitDispatchedEvents()
            readAll()
        }
    }

    public override nonisolated static func reduce(_ state: InboxState, _ event: InboxEvent) -> InboxState {
        var state = state
        switch event {
        case .selected(let category):
            state.category = category
        case .firstPageStarted, .firstPageLoaded, .firstPageFailed, .morePageStarted, .morePageLoaded,
            .morePageFailed:
            reducePage(&state, event)
        case .pullToRefreshStarted(let category):
            // 새로고침이 읽던 다음 페이지를 취소하므로 그 표시와 실패 표시를 여기서 거둡니다.
            state.pages[category, default: InboxPageState()].isLoadingMore = false
            state.pages[category, default: InboxPageState()].loadMoreFailed = false
        case .pullToRefreshFinished:
            state.finishedPullToRefreshes += 1
        case .markedRead(let id):
            state.readIds.insert(id)
            for category in NotificationCategory.allCases {
                state.pages[category] = state.page(category).markingRead { $0.id == id }
            }
        case .allMarkedRead(let date):
            state.isReadingAll = true
            state.allReadAt = date
            for category in NotificationCategory.allCases {
                state.pages[category] = state.page(category).markingRead { _ in true }
            }
            state.unread = .zero
        case .readAllSucceeded:
            state.isReadingAll = false
            state.allReadAt = nil
        case .readAllFailed(let snapshot):
            state.isReadingAll = false
            state.allReadAt = snapshot.allReadAt
            state.unread = snapshot.unread
            for category in NotificationCategory.allCases {
                var page = state.page(category)
                page.items = page.items.map {
                    var item = $0
                    if snapshot.unreadIds.contains(item.id) { item.isRead = false }
                    return item
                }
                state.pages[category] = page
            }
        case .unreadChanged(let count):
            state.unread = count
        }
        return state
    }

    private nonisolated static func reducePage(_ state: inout InboxState, _ event: InboxEvent) {
        switch event {
        case .firstPageStarted(let category):
            state.pages[category, default: InboxPageState()].load = .loading
        case .firstPageLoaded(let category, let page):
            state.pages[category] = InboxPageState(
                load: .loaded,
                items: page.items.map { state.applyingRead($0) },
                nextCursor: page.nextCursor
            )
        case .firstPageFailed(let category):
            // 이미 받은 목록이 있으면(새로고침 실패) 그대로 둡니다.
            let hasItems = !state.page(category).items.isEmpty
            state.pages[category, default: InboxPageState()].load = hasItems ? .loaded : .failed
        case .morePageStarted(let category):
            state.pages[category, default: InboxPageState()].isLoadingMore = true
            state.pages[category, default: InboxPageState()].loadMoreFailed = false
        case .morePageLoaded(let category, let page):
            var current = state.page(category)
            var seen = Set(current.items.map(\.id))
            current.items += page.items.filter { seen.insert($0.id).inserted }.map { state.applyingRead($0) }
            current.nextCursor = page.nextCursor
            current.isLoadingMore = false
            state.pages[category] = current
        case .morePageFailed(let category):
            state.pages[category, default: InboxPageState()].isLoadingMore = false
            state.pages[category, default: InboxPageState()].loadMoreFailed = true
        default:
            break
        }
    }

    private func observeUnread() {
        let counter = counter
        let counts = Observations { counter.count }
        launch(Work.unread) { output throws(CancellationError) in
            for await count in counts {
                await output.send(.unreadChanged(count))
            }
        }
    }

    private func loadFirstPage(_ category: NotificationCategory) {
        let api = api
        dispatch(.firstPageStarted(category))
        launch(Work.page(category), policy: .restart) { output throws(CancellationError) in
            switch try await api.page(category, after: nil) {
            case .success(let page): await output.send(.firstPageLoaded(category, page))
            case .failure: await output.send(.firstPageFailed(category))
            }
        }
        counter.refresh()
    }

    private func loadMore(_ category: NotificationCategory, after cursor: String?) {
        let api = api
        dispatch(.morePageStarted(category))
        launch(Work.page(category), policy: .singleFlight) { output throws(CancellationError) in
            switch try await api.page(category, after: cursor) {
            case .success(let page): await output.send(.morePageLoaded(category, page))
            case .failure: await output.send(.morePageFailed(category))
            }
        }
    }

    /// 당겨서 새로고침입니다. 실패하면 보던 목록을 두고 짧은 토스트를 냅니다.
    private func refresh(_ category: NotificationCategory) {
        let api = api
        dispatch(.pullToRefreshStarted(category))
        launch(Work.page(category), policy: .restart) { output throws(CancellationError) in
            switch try await api.page(category, after: nil) {
            case .success(let page): await output.send(.firstPageLoaded(category, page))
            case .failure: await output.emit(.refreshFailed)
            }
            await output.send(.pullToRefreshFinished)
        }
        counter.refresh()
    }

    private func open(_ notification: InboxNotification) {
        // 같은 카드를 연달아 누르면 이동이 두 번 쌓이지 않게 처리 중에는 무시합니다.
        guard openingIds.insert(notification.id).inserted else { return }
        defer { openingIds.remove(notification.id) }
        if let event = AnalyticsEvent.notificationOpened(deepLink: notification.deepLink, type: notification.type) {
            analytics.track(event)
        }
        markRead(notification)
        if let destination = notification.destination {
            emit(.navigate(destination))
        }
    }

    private func markRead(_ notification: InboxNotification) {
        guard !notification.isRead, !state.readIds.contains(notification.id) else { return }
        dispatch(.markedRead(notification.id))
        counter.set(counter.count.readingOne(in: notification.category))
        let api = api
        let counter = counter
        let id = notification.id
        // 화면이 사라져도 읽음 요청은 끝까지 보냅니다. 실패해도 되돌리지 않고 수만 다시 읽습니다.
        Task {
            _ = try? await api.markRead(id)
            counter.refresh()
        }
    }

    private func readAll() {
        guard state.canReadAll else { return }
        let unreadIds = Set(
            NotificationCategory.allCases.flatMap { state.page($0).items.filter { !$0.isRead }.map(\.id) }
        )
        let snapshot = InboxState.Snapshot(unreadIds: unreadIds, allReadAt: state.allReadAt, unread: state.unread)
        let counterSnapshot = counter.count
        dispatch(.allMarkedRead(at: clock.now()))
        counter.set(.zero)
        let api = api
        let counter = counter
        // 화면이 먼저 사라져도 요청과 수 되돌리기는 끝까지 갑니다. 화면 반영만 Store 작업으로 기다립니다.
        let request = Task { @MainActor () -> Bool in
            let succeeded = if case .success = try? await api.markAllRead() { true } else { false }
            if !succeeded { counter.set(counterSnapshot) }
            counter.refresh()
            return succeeded
        }
        launch(Work.readAll, policy: .singleFlight) { output throws(CancellationError) in
            if await request.value {
                await output.send(.readAllSucceeded)
            } else {
                await output.send(.readAllFailed(restoring: snapshot))
                await output.emit(.readAllFailed)
            }
        }
    }
}

extension InboxIntent {
    fileprivate var isRetryMore: Bool {
        if case .retryMore = self { return true }
        return false
    }
}

extension InboxState {
    fileprivate func applyingRead(_ item: InboxNotification) -> InboxNotification {
        var item = item
        if readIds.contains(item.id) { item.isRead = true }
        if let allReadAt, let createdAt = item.createdAt, createdAt <= allReadAt { item.isRead = true }
        return item
    }
}

extension InboxPageState {
    fileprivate func markingRead(where matches: (InboxNotification) -> Bool) -> InboxPageState {
        var page = self
        page.items = items.map {
            var item = $0
            if matches(item) { item.isRead = true }
            return item
        }
        return page
    }
}
