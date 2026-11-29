import ManyakCommon
import Observation

public enum NoticeListIntent: Sendable {
    /// 화면이 보였습니다. 처음 한 번 첫 페이지를 읽습니다.
    case appeared
    case retry
    /// 목록 끝에 가까워졌습니다. 다음 페이지가 있고 조회 중이 아니며 앞 실패가 없을 때만 읽습니다.
    case reachEnd
    /// 다음 페이지 실패 뒤의 다시 시도입니다.
    case retryMore
    /// 당겨서 새로고침입니다. 목록이 있을 때만 화면이 붙이며 읽던 다음 페이지를 취소하고 첫 페이지로 바꿉니다.
    /// 실패하면 보던 목록을 두고 짧은 토스트를 냅니다.
    case pullToRefresh
}

public enum NoticeListEvent: Sendable {
    case firstPageStarted
    case firstPageLoaded(NoticePage)
    case firstPageFailed
    case morePageStarted
    case morePageLoaded(NoticePage)
    case morePageFailed
    case pullToRefreshStarted
    case refreshed(NoticePage)
    case pullToRefreshFinished
}

public enum NoticeListEffect: Equatable, Sendable {
    case refreshFailed
}

public enum NoticeListLoad: Equatable, Sendable {
    case loading
    case failed
    case loaded
}

public struct NoticeListState: Equatable, Sendable {
    var load = NoticeListLoad.loading
    var notices: [NoticeSummary] = []
    var nextCursor: String?
    var isLoadingMore = false
    var loadMoreFailed = false
    /// 끝난 당겨서 새로고침 수입니다. 화면의 새로고침 표시자가 이 값이 늘 때까지 기다립니다.
    var finishedPullToRefreshes = 0

    var loadsMoreAtEnd: Bool {
        load == .loaded && nextCursor != nil && !isLoadingMore && !loadMoreFailed
    }
}

/// 공지 목록의 Store입니다. 커서를 이어 붙이고 다음 페이지 실패 뒤에는 자동으로 다시 읽지 않습니다.
@MainActor
public final class NoticeListStore: MviStore<NoticeListIntent, NoticeListEvent, NoticeListState, NoticeListEffect> {
    /// 첫 페이지, 새로고침과 다음 페이지는 한 작업 키라 동시에 돌지 않습니다. 첫 페이지와 새로고침은 진행 중인 조회를
    /// 취소하고 새로 시작하며 다음 페이지는 다른 조회가 돌 때 시작하지 않습니다.
    private enum Work: Hashable {
        case page
    }

    private let api: any NoticeReading
    private var hasAppeared = false

    public convenience init(api: NoticeAPI) {
        self.init(reading: api)
    }

    init(reading api: any NoticeReading) {
        self.api = api
        super.init(initialState: NoticeListState())
    }

    public override func handle(_ intent: NoticeListIntent) async {
        switch intent {
        case .appeared:
            guard !hasAppeared else { return }
            hasAppeared = true
            loadFirstPage()
        case .retry:
            loadFirstPage()
        case .reachEnd:
            await awaitDispatchedEvents()
            guard state.loadsMoreAtEnd, !isRunning(Work.page) else { return }
            loadMore()
        case .retryMore:
            await awaitDispatchedEvents()
            guard state.load == .loaded, state.nextCursor != nil, !isRunning(Work.page) else { return }
            loadMore()
        case .pullToRefresh:
            pullToRefresh()
        }
    }

    public override nonisolated static func reduce(
        _ state: NoticeListState,
        _ event: NoticeListEvent
    ) -> NoticeListState {
        var state = state
        switch event {
        case .firstPageStarted:
            state.load = .loading
        case .firstPageLoaded(let page), .refreshed(let page):
            state.load = .loaded
            state.notices = page.items
            state.nextCursor = page.nextCursor
            state.isLoadingMore = false
            state.loadMoreFailed = false
        case .firstPageFailed:
            state.load = .failed
            state.notices = []
        case .pullToRefreshStarted:
            // 새로고침이 읽던 다음 페이지를 취소하므로 그 표시와 실패 표시를 여기서 거둡니다.
            state.isLoadingMore = false
            state.loadMoreFailed = false
        case .morePageStarted:
            state.isLoadingMore = true
            state.loadMoreFailed = false
        case .morePageLoaded(let page):
            state.isLoadingMore = false
            state.notices = state.notices.appendingUnique(page.items)
            state.nextCursor = page.nextCursor
        case .morePageFailed:
            state.isLoadingMore = false
            state.loadMoreFailed = true
        case .pullToRefreshFinished:
            state.finishedPullToRefreshes += 1
        }
        return state
    }

    private func loadFirstPage() {
        let api = api
        dispatch(.firstPageStarted)
        launch(Work.page, policy: .restart) { output throws(CancellationError) in
            switch try await api.page(after: nil) {
            case .success(let page): await output.send(.firstPageLoaded(page))
            case .failure: await output.send(.firstPageFailed)
            }
        }
    }

    private func pullToRefresh() {
        let api = api
        dispatch(.pullToRefreshStarted)
        launch(Work.page, policy: .restart) { output throws(CancellationError) in
            switch try await api.page(after: nil) {
            case .success(let page): await output.send(.refreshed(page))
            case .failure: await output.emit(.refreshFailed)
            }
            await output.send(.pullToRefreshFinished)
        }
    }

    private func loadMore() {
        let api = api
        let cursor = state.nextCursor
        dispatch(.morePageStarted)
        launch(Work.page, policy: .singleFlight) { output throws(CancellationError) in
            switch try await api.page(after: cursor) {
            case .success(let page): await output.send(.morePageLoaded(page))
            case .failure: await output.send(.morePageFailed)
            }
        }
    }
}
