import ManyakCommon

public enum BlockedAuthorListIntent: Sendable {
    /// 화면이 보였습니다. 보일 때마다 첫 페이지를 읽으며 이미 읽은 목록이 있으면 그대로 둔 채 바꿉니다.
    case appeared
    case retry
    /// 목록 끝에 가까워졌습니다. 다음 페이지가 있고 조회 중이 아니며 앞 실패가 없을 때만 읽습니다.
    case reachEnd
    /// 다음 페이지 실패 뒤의 다시 시도입니다.
    case retryMore
    case unblock(id: String)
}

public enum BlockedAuthorListEvent: Sendable {
    case firstPageStarted
    case firstPageLoaded(BlockedAuthorPage)
    case firstPageFailed
    case morePageStarted
    case morePageLoaded(BlockedAuthorPage)
    case morePageFailed
    case unblockStarted(id: String)
    case unblocked(id: String)
    case unblockFailed(id: String)
}

public enum BlockedAuthorListEffect: Equatable, Sendable {
    case unblocked
    case unblockFailed
}

public struct BlockedAuthorListState: Equatable, Sendable {
    enum Load: Equatable, Sendable {
        case loading
        case failed
        case loaded
    }

    var load = Load.loading
    /// 첫 페이지 조회 중입니다. 다시 들어와 읽는 동안에는 `load`가 바뀌지 않아 따로 둡니다.
    var isLoadingFirst = false
    var authors: [BlockedAuthor] = []
    var nextCursor: String?
    var isLoadingMore = false
    var loadMoreFailed = false
    /// 해제 요청 중인 항목입니다.
    var unblocking: Set<String> = []
    /// 이 조회를 시작한 뒤 해제한 항목입니다. 해제 전에 만들어진 응답이 늦게 와도 되살리지 않습니다.
    var unblocked: Set<String> = []

    /// 끝난 조회 수입니다. 끝 행이 계속 보이는 짧은 목록에서도 조회가 끝날 때마다 이어 읽기를 다시 판정하게 합니다.
    var finishedLoads = 0

    var canLoadMore: Bool {
        load == .loaded && nextCursor != nil && !isLoadingFirst && !isLoadingMore
    }

    /// 읽은 항목을 모두 해제해도 다음 페이지가 남아 있으면 빈 목록이 아닙니다.
    var isEmpty: Bool {
        load == .loaded && authors.isEmpty && nextCursor == nil
    }

    fileprivate func merging(_ items: [BlockedAuthor], into current: [BlockedAuthor]) -> [BlockedAuthor] {
        var seen = unblocked.union(current.map(\.id))
        return current + items.filter { seen.insert($0.id).inserted }
    }
}

/// 차단 목록의 Store입니다. 커서를 이어 붙이고, 해제는 항목마다 따로 진행합니다.
@MainActor
public final class BlockedAuthorListStore: MviStore<
    BlockedAuthorListIntent, BlockedAuthorListEvent, BlockedAuthorListState, BlockedAuthorListEffect
>
{
    /// 첫 페이지와 다음 페이지는 한 작업 키라 동시에 돌지 않습니다. 다음 페이지를 읽을지는 상태로만 판정합니다.
    private enum Work: Hashable {
        case page
        case unblock(id: String)
    }

    private let api: any BlockedAuthorAccess

    public convenience init(api: BlockedAuthorAPI) {
        self.init(access: api)
    }

    init(access api: any BlockedAuthorAccess) {
        self.api = api
        super.init(initialState: BlockedAuthorListState())
    }

    public override func handle(_ intent: BlockedAuthorListIntent) async {
        await awaitDispatchedEvents()
        switch intent {
        case .appeared, .retry:
            loadFirstPage()
        case .reachEnd:
            guard state.canLoadMore, !state.loadMoreFailed else { return }
            loadMore()
        case .retryMore:
            guard state.canLoadMore else { return }
            loadMore()
        case .unblock(let id):
            unblock(id)
        }
    }

    public override nonisolated static func reduce(
        _ state: BlockedAuthorListState,
        _ event: BlockedAuthorListEvent
    ) -> BlockedAuthorListState {
        var state = state
        switch event {
        case .firstPageStarted:
            if state.load == .failed { state.load = .loading }
            state.isLoadingFirst = true
            state.isLoadingMore = false
            state.loadMoreFailed = false
            state.unblocked = []
        case .firstPageLoaded(let page):
            state.load = .loaded
            state.isLoadingFirst = false
            state.finishedLoads += 1
            state.authors = state.merging(page.items, into: [])
            state.nextCursor = page.nextCursor
        case .firstPageFailed:
            // 다시 들어와 읽다 실패하면 보던 항목을 둡니다. 보던 항목이 없으면 빈 목록으로 오해하지 않게 실패로 바꿉니다.
            if state.authors.isEmpty { state.load = .failed }
            state.isLoadingFirst = false
            state.finishedLoads += 1
        case .morePageStarted:
            state.isLoadingMore = true
            state.loadMoreFailed = false
        case .morePageLoaded(let page):
            state.isLoadingMore = false
            state.finishedLoads += 1
            state.authors = state.merging(page.items, into: state.authors)
            state.nextCursor = page.nextCursor
        case .morePageFailed:
            state.isLoadingMore = false
            state.loadMoreFailed = true
        case .unblockStarted(let id):
            state.unblocking.insert(id)
        case .unblocked(let id):
            state.unblocking.remove(id)
            state.unblocked.insert(id)
            state.authors.removeAll { $0.id == id }
        case .unblockFailed(let id):
            state.unblocking.remove(id)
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

    private func loadMore() {
        let api = api
        let cursor = state.nextCursor
        dispatch(.morePageStarted)
        launch(Work.page, policy: .restart) { output throws(CancellationError) in
            switch try await api.page(after: cursor) {
            case .success(let page): await output.send(.morePageLoaded(page))
            case .failure: await output.send(.morePageFailed)
            }
        }
    }

    private func unblock(_ id: String) {
        guard state.authors.contains(where: { $0.id == id }), !state.unblocking.contains(id) else { return }
        let api = api
        let started = launch(Work.unblock(id: id), policy: .singleFlight) { output throws(CancellationError) in
            switch try await api.unblock(id: id) {
            case .success:
                await output.send(.unblocked(id: id))
                await output.emit(.unblocked)
            case .failure:
                await output.send(.unblockFailed(id: id))
                await output.emit(.unblockFailed)
            }
        }
        if started { dispatch(.unblockStarted(id: id)) }
    }
}
