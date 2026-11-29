import Foundation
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
    case pullToRefreshFinished
    case markedRead(String)
    case allMarkedRead(at: Date)
    case readAllFinished(restoring: InboxState.Snapshot?)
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
    /// 모두 읽음 실패 때 되돌릴 두 분류 목록과 수입니다.
    public struct Snapshot: Equatable, Sendable {
        let pages: [NotificationCategory: InboxPageState]
        let readIds: Set<String>
        let allReadAt: Date?
        let unread: UnreadCount
    }

    var category = NotificationCategory.news
    var pages: [NotificationCategory: InboxPageState] = [.news: InboxPageState(), .activity: InboxPageState()]
    /// 이 화면에서 읽음으로 바꾼 알림입니다. 읽음 요청 전에 시작한 조회의 응답이 늦게 와도 읽음을 되돌리지 않습니다.
    var readIds: Set<String> = []
    /// 모두 읽음을 누른 시각입니다. 그 전에 만들어진 알림은 늦게 온 조회 응답에서도 읽음으로 둡니다.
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
    private var hasAppeared = false

    public convenience init(api: InboxAPI, counter: NotificationUnreadCounter) {
        self.init(requests: api, counter: counter)
    }

    init(requests api: any InboxRequesting, counter: NotificationUnreadCounter) {
        self.api = api
        self.counter = counter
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
        case .readAllFinished(let snapshot):
            state.isReadingAll = false
            if let snapshot {
                state.pages = snapshot.pages
                state.readIds = snapshot.readIds
                state.allReadAt = snapshot.allReadAt
                state.unread = snapshot.unread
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
        let isRead = notification.isRead || state.readIds.contains(notification.id)
        if !isRead {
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
        if let destination = notification.destination {
            emit(.navigate(destination))
        }
    }

    private func readAll() {
        guard state.canReadAll else { return }
        let snapshot = InboxState.Snapshot(
            pages: state.pages,
            readIds: state.readIds,
            allReadAt: state.allReadAt,
            unread: state.unread
        )
        let counterSnapshot = counter.count
        dispatch(.allMarkedRead(at: Date()))
        counter.set(.zero)
        let api = api
        let counter = counter
        launch(Work.readAll, policy: .singleFlight) { output throws(CancellationError) in
            let result = try await api.markAllRead()
            if case .failure = result {
                await counter.set(counterSnapshot)
                await output.send(.readAllFinished(restoring: snapshot))
                await output.emit(.readAllFailed)
            } else {
                await output.send(.readAllFinished(restoring: nil))
            }
            await counter.refresh()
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
