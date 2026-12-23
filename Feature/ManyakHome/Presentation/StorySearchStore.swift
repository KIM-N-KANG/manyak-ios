import ManyakAnalytics
import ManyakCommon
import Observation

public enum StorySearchIntent: Sendable {
    /// 화면이 처음 보였습니다. 최근 검색어를 따라가고 대표 장르를 한 번 읽습니다.
    case appeared
    /// 키보드의 검색, 최근 검색어 칩, 대표 장르 칩입니다. 앞뒤 공백을 뺀 2자 이상만 찾습니다.
    case submit(String)
    /// 입력의 지우기입니다. 검색 전 화면으로 돌아갑니다.
    case clear
    /// 작성자를 차단하거나 해제했습니다. 보던 결과가 있으면 비우고 같은 검색어로 다시 찾습니다.
    case authorBlocksChanged
    case retry
    case retryMore
    case itemAppeared(index: Int)
    case removeRecent(String)
    case clearRecent
    case storyTapped(storyId: String, position: Int)
    case storyImpressed(storyId: String, position: Int)
}

public enum StorySearchEvent: Sendable {
    case recentChanged([String])
    case genresLoaded([String])
    case searchStarted(String)
    case cleared
    case retryStarted
    case firstPageLoaded(StoryPage)
    case firstPageFailed
    case moreStarted
    case moreLoaded(StoryPage)
    case moreFailed
}

public enum StorySearchEffect: Equatable, Sendable {
    /// 2자 미만을 제출했습니다. 요청하지 않고 길이를 안내합니다.
    case queryTooShort
    case openStory(storyId: String)
}

public struct StorySearchState: Equatable, Sendable {
    /// 제출한 검색어입니다. 없으면 검색 전 화면입니다. 입력 중인 글자는 화면이 가집니다.
    public internal(set) var query: String?
    var recentTerms: [String] = []
    var featuredGenres: [String] = []
    public internal(set) var items: [StorySummary] = []
    var nextCursor: String?
    var firstPage = StoryListLoad.idle
    var more = StoryListLoad.idle
    /// 새 검색어를 제출하거나 차단이 바뀌어 다시 찾을 때마다 오릅니다. 화면은 이 값이 바뀌면 결과를 맨 위부터 보입니다.
    var searchNumber = 0

    var content: StorySearchContent {
        guard query != nil else { return .home }
        switch firstPage {
        case .loading: return .loading
        case .failed: return .failed
        case .idle: return items.isEmpty ? .empty : .grid
        }
    }

    var trailingSkeletonCount: Int {
        more == .loading ? nextPageSkeletonCount(items.count) : 0
    }
}

enum StorySearchContent: Equatable {
    case home
    case loading
    case failed
    case empty
    case grid
}

/// 스토리 검색의 Store입니다. 제출한 검색어, 결과와 커서를 메모리에 둡니다.
///
/// 새 검색은 진행 중 검색을 취소해 늦은 응답이 새 결과를 바꾸지 않게 합니다. 서버가 결과에서 비공개로 바뀐 스토리를 빼
/// 빈 페이지가 올 수 있어, 비었는데 다음 커서가 있으면 이어 받고 다음 페이지가 없을 때만 결과 없음을 보입니다.
@MainActor
public final class StorySearchStore: MviStore<StorySearchIntent, StorySearchEvent, StorySearchState, StorySearchEffect>
{
    private enum Work: Hashable {
        case recents
        case genres
        case page
        case authorBlocks
    }

    private let pages: any StorySearchPages
    private let genres: any FeaturedGenreList
    private let recents: any RecentStorySearchAccess
    private let authorBlocks: AuthorBlockChanges
    private let analytics: any AnalyticsTracking
    private var impressions: AnalyticsImpressions
    private var hasAppeared = false

    /// 서버와 Android처럼 UTF-16 단위로 셉니다. 서버는 앞뒤 공백을 뺀 2~100자를 받습니다.
    static let minimumQueryLength = 2
    static let maximumQueryLength = 100

    static func isSearchable(_ query: String) -> Bool {
        query.utf16.count >= minimumQueryLength
    }

    public init(
        pages: any StorySearchPages,
        genres: any FeaturedGenreList,
        recents: any RecentStorySearchAccess,
        authorBlocks: AuthorBlockChanges,
        analytics: any AnalyticsTracking,
        clock: any AppClock
    ) {
        self.pages = pages
        self.genres = genres
        self.recents = recents
        self.authorBlocks = authorBlocks
        self.analytics = analytics
        impressions = AnalyticsImpressions(clock: clock)
        var initial = StorySearchState()
        initial.recentTerms = recents.terms
        super.init(initialState: initial)
    }

    public override func handle(_ intent: StorySearchIntent) async {
        switch intent {
        case .appeared:
            guard !hasAppeared else { return }
            hasAppeared = true
            observeRecents()
            observeAuthorBlocks()
            loadGenres()
        case .submit(let term):
            submit(term)
        case .clear:
            cancel(Work.page)
            dispatch(.cleared)
        case .authorBlocksChanged, .retry, .itemAppeared, .retryMore:
            await handlePaging(intent)
        case .removeRecent(let term):
            recents.remove(term)
        case .clearRecent:
            recents.clear()
        case .storyTapped(let storyId, let position):
            analytics.track(.storyCardClicked(storyId: storyId, position: position, section: .search))
            emit(.openStory(storyId: storyId))
        case .storyImpressed(let storyId, let position):
            if impressions.shouldRecord(storyId) {
                analytics.track(.storyCardImpressed(storyId: storyId, position: position, section: .search))
            }
        }
    }

    private func submit(_ term: String) {
        let query = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Self.isSearchable(query) else {
            emit(.queryTooShort)
            return
        }
        // 요청 전에 남겨 결과를 받지 못해도 최근 검색어로 다시 쓸 수 있습니다.
        recents.add(query)
        dispatch(.searchStarted(query))
        loadFirstPage(query)
    }

    /// 지금 결과에 이어지는 요청입니다. 잠금과 커서를 state로 정하므로 앞 Event의 반영을 기다립니다.
    private func handlePaging(_ intent: StorySearchIntent) async {
        await awaitDispatchedEvents()
        switch intent {
        case .authorBlocksChanged:
            // 사용자가 새로 찾은 것이 아니므로 최근 검색어에는 남기지 않습니다.
            guard let query = state.query else { return }
            dispatch(.searchStarted(query))
            loadFirstPage(query)
        case .retry:
            guard let query = state.query, state.firstPage == .failed else { return }
            dispatch(.retryStarted)
            loadFirstPage(query)
        case .itemAppeared(let index):
            guard index >= state.items.count - ExploreState.prefetchDistance, state.more == .idle else { return }
            loadMore()
        case .retryMore:
            guard state.more == .failed else { return }
            loadMore()
        default:
            break
        }
    }

    public override nonisolated static func reduce(
        _ state: StorySearchState,
        _ event: StorySearchEvent
    ) -> StorySearchState {
        var state = state
        switch event {
        case .recentChanged(let terms):
            state.recentTerms = terms
        case .genresLoaded(let genres):
            state.featuredGenres = genres
        case .searchStarted(let query):
            state.query = query
            state.items = []
            state.nextCursor = nil
            state.firstPage = .loading
            state.more = .idle
            state.searchNumber += 1
        case .cleared:
            state.query = nil
            state.items = []
            state.nextCursor = nil
            state.firstPage = .idle
            state.more = .idle
        case .retryStarted:
            state.firstPage = .loading
        case .firstPageLoaded(let page):
            state.items = removingDuplicateStories(page.items, after: [])
            state.nextCursor = page.nextCursor
            state.firstPage = .idle
        case .firstPageFailed:
            state.items = []
            state.nextCursor = nil
            state.firstPage = .failed
        case .moreStarted:
            state.more = .loading
        case .moreLoaded(let page):
            state.items += removingDuplicateStories(page.items, after: state.items)
            state.nextCursor = page.nextCursor
            state.more = .idle
        case .moreFailed:
            state.more = .failed
        }
        return state
    }

    private func observeRecents() {
        let recents = recents
        let terms = Observations { recents.terms }
        launch(Work.recents) { output throws(CancellationError) in
            for await value in terms {
                await output.send(.recentChanged(value))
            }
        }
    }

    /// 스토리 상세가 덮은 동안에도 받아 돌아왔을 때 차단한 작성자의 카드가 남지 않게 합니다.
    private func observeAuthorBlocks() {
        let changes = authorBlocks.changes()
        launch(Work.authorBlocks) { [weak self] _ throws(CancellationError) in
            for await _ in changes { await self?.send(.authorBlocksChanged) }
        }
    }

    /// 대표 장르를 받지 못하면 장르 구역만 숨기고 알리지 않습니다.
    private func loadGenres() {
        let genres = genres
        launch(Work.genres) { output throws(CancellationError) in
            if case .success(let names) = try await genres.featuredGenres() {
                await output.send(.genresLoaded(names))
            }
        }
    }

    private func loadFirstPage(_ query: String) {
        let pages = pages
        launch(Work.page, policy: .restart) { output throws(CancellationError) in
            switch try await Self.fetchUntilItems(pages, query: query, after: nil) {
            case .success(let page): await output.send(.firstPageLoaded(page))
            case .failure: await output.send(.firstPageFailed)
            }
        }
    }

    private func loadMore() {
        guard let query = state.query, let cursor = state.nextCursor, state.firstPage == .idle else { return }
        let pages = pages
        let started = launch(Work.page) { output throws(CancellationError) in
            switch try await Self.fetchUntilItems(pages, query: query, after: cursor) {
            case .success(let page): await output.send(.moreLoaded(page))
            case .failure: await output.send(.moreFailed)
            }
        }
        if started { dispatch(.moreStarted) }
    }

    /// 빈 페이지에 다음 커서가 있으면 이어 받습니다. 항목이 오거나 다음 페이지가 없을 때 돌려줍니다.
    private nonisolated static func fetchUntilItems(
        _ pages: any StorySearchPages,
        query: String,
        after cursor: String?
    ) async throws(CancellationError) -> DomainResult<StoryPage> {
        var cursor = cursor
        while true {
            let result = try await pages.searchPage(query: query, after: cursor)
            guard case .success(let page) = result, page.items.isEmpty, let next = page.nextCursor else {
                return result
            }
            // 같은 커서가 다시 오면 서버가 앞으로 나아가지 못하는 것이라 그 빈 페이지를 끝으로 봅니다.
            guard next != cursor else { return .success(StoryPage(items: [], nextCursor: nil)) }
            cursor = next
        }
    }
}
