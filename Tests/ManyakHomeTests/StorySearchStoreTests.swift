import Foundation
import ManyakCommon
import ManyakTesting
import Testing

@testable import ManyakHome

@MainActor
@Suite("스토리 검색 Store")
struct StorySearchStoreTests {
    private let analytics = AnalyticsLog()
    private let pages = FakeSearchPages()
    private let recents = RecentStorySearches(defaults: makeDefaults())
    private let authorBlocks = AuthorBlockChanges()

    private func makeStore(
        genres: DomainResult<[String]> = .success(["판타지", "로맨스"])
    ) -> (StorySearchStore, CollectedEffects<StorySearchEffect>) {
        let store = StorySearchStore(
            pages: pages,
            genres: FakeGenres(result: genres),
            recents: recents,
            authorBlocks: authorBlocks,
            analytics: analytics,
            clock: ManualClock()
        )
        let effects = CollectedEffects(store.effects())
        store.send(.appeared)
        return (store, effects)
    }

    @Test("검색 전에는 최근 검색어와 대표 장르를 보이고 장르를 받지 못하면 그 구역만 비운다")
    func homeShowsRecentsAndGenres() async {
        recents.add("시계공")
        let (store, _) = makeStore()
        #expect(await waitUntil { store.state.featuredGenres == ["판타지", "로맨스"] })
        #expect(store.state.content == .home)
        #expect(store.state.recentTerms == ["시계공"])

        let genres = FakeGenres(result: .failure(.network))
        let failing = StorySearchStore(
            pages: pages,
            genres: genres,
            recents: recents,
            authorBlocks: authorBlocks,
            analytics: analytics,
            clock: ManualClock()
        )
        failing.send(.appeared)
        // 실패는 Event를 보내지 않으므로 호출이 끝난 뒤에도 장르 구역은 비어 있습니다.
        #expect(await waitUntil { genres.callCount == 1 })
        #expect(failing.state.featuredGenres.isEmpty)
        #expect(failing.state.recentTerms == ["시계공"])
    }

    @Test("앞뒤 공백을 뺀 2자 미만은 요청하지 않고 길이를 안내한다")
    func rejectsShortQuery() async {
        let (store, effects) = makeStore()
        store.send(.submit(" 가 "))
        #expect(await waitUntil { effects.received == [.queryTooShort] })
        #expect(pages.requests.isEmpty)
        #expect(store.state.query == nil)
        #expect(recents.terms.isEmpty)
    }

    @Test("제출하면 요청 전에 최근 검색어 맨 앞에 남기고 다음 페이지는 같은 검색어와 받은 커서로 잇는다")
    func searchesAndPages() async {
        let (store, _) = makeStore()
        recents.add("판타지")
        store.send(.submit("  시계공  "))
        #expect(await waitUntil { pages.calls.waitingCount == 1 && store.state.content == .loading })
        #expect(recents.terms == ["시계공", "판타지"])
        pages.calls.resolve(.success(page(1...6, next: "c1")))
        #expect(await waitUntil { store.state.content == .grid && store.state.items.count == 6 })

        store.send(.itemAppeared(index: 2))
        #expect(await waitUntil { pages.calls.waitingCount == 1 && store.state.trailingSkeletonCount == 4 })
        pages.calls.resolve(.success(page(7...8, next: nil)))
        #expect(await waitUntil { store.state.items.count == 8 })
        #expect(pages.requests == [.init(query: "시계공", cursor: nil), .init(query: "시계공", cursor: "c1")])
    }

    @Test("빈 페이지에 다음 커서가 있으면 이어 받고 끝까지 비면 결과 없음이다")
    func followsEmptyPages() async {
        let (store, _) = makeStore()
        store.send(.submit("없는 이야기"))
        #expect(await waitUntil { pages.calls.waitingCount == 1 })
        pages.calls.resolve(.success(StoryPage(items: [], nextCursor: "c1")))
        #expect(await waitUntil { pages.calls.waitingCount == 1 && pages.requests.count == 2 })
        pages.calls.resolve(.success(StoryPage(items: [], nextCursor: nil)))
        #expect(await waitUntil { store.state.content == .empty })
        #expect(pages.requests.map(\.cursor) == [nil, "c1"])
    }

    @Test("첫 조회가 실패하면 실패 화면이고 다시 시도는 같은 검색어로 처음부터 찾는다")
    func retriesFromStart() async {
        let (store, _) = makeStore()
        store.send(.submit("시계공"))
        #expect(await waitUntil { pages.calls.waitingCount == 1 })
        pages.calls.resolve(.failure(.server(status: 503, code: nil, requestId: nil)))
        #expect(await waitUntil { store.state.content == .failed })

        store.send(.retry)
        #expect(await waitUntil { pages.calls.waitingCount == 1 && store.state.content == .loading })
        pages.calls.resolve(.success(page(1...2, next: nil)))
        #expect(await waitUntil { store.state.content == .grid })
        #expect(pages.requests == [.init(query: "시계공", cursor: nil), .init(query: "시계공", cursor: nil)])
    }

    @Test("새 검색은 진행 중 검색을 취소해 늦은 응답이 새 결과를 바꾸지 않고 결과 번호를 올린다")
    func newSearchCancelsOld() async {
        let (store, _) = makeStore()
        store.send(.submit("첫 검색"))
        #expect(await waitUntil { pages.calls.waitingCount == 1 })
        store.send(.submit("둘째 검색"))
        #expect(await waitUntil { pages.calls.callCount == 2 && pages.calls.waitingCount == 1 })
        pages.calls.resolve(.success(page(5...5, next: nil)))
        #expect(await waitUntil { store.state.items.map(\.id) == ["s5"] })
        #expect(store.state.query == "둘째 검색")
        #expect(store.state.searchNumber == 2)
    }

    @Test("지우기는 진행 중 검색을 멈추고 검색 전 화면으로 돌아간다")
    func clearReturnsHome() async {
        let (store, _) = makeStore()
        store.send(.submit("시계공"))
        #expect(await waitUntil { pages.calls.waitingCount == 1 })
        store.send(.clear)
        #expect(await waitUntil { store.state.content == .home && pages.calls.waitingCount == 0 })
        #expect(store.state.items.isEmpty)
    }

    @Test("최근 검색어를 하나씩 또는 모두 지운다")
    func removesRecents() async {
        recents.add("하나")
        recents.add("둘")
        let (store, _) = makeStore()
        store.send(.removeRecent("하나"))
        #expect(await waitUntil { store.state.recentTerms == ["둘"] })
        store.send(.clearRecent)
        #expect(await waitUntil { store.state.recentTerms.isEmpty })
    }

    @Test("다음 페이지가 실패하면 받은 결과를 두고 다시 시도가 같은 검색어와 커서로 잇는다")
    func moreFailureRetries() async {
        let (store, _) = makeStore()
        store.send(.submit("시계공"))
        #expect(await waitUntil { pages.calls.waitingCount == 1 })
        pages.calls.resolve(.success(page(1...4, next: "c1")))
        #expect(await waitUntil { store.state.items.count == 4 })
        store.send(.itemAppeared(index: 3))
        #expect(await waitUntil { pages.calls.waitingCount == 1 })
        pages.calls.resolve(.failure(.network))
        #expect(await waitUntil { store.state.more == .failed })
        #expect(store.state.items.count == 4)

        store.send(.retryMore)
        #expect(await waitUntil { pages.calls.waitingCount == 1 && store.state.more == .loading })
        pages.calls.resolve(.success(page(5...6, next: nil)))
        #expect(await waitUntil { store.state.items.count == 6 })
        #expect(pages.requests.suffix(2) == [.init(query: "시계공", cursor: "c1"), .init(query: "시계공", cursor: "c1")])
    }

    @Test("빈 페이지가 같은 커서를 다시 주면 더 받지 않고 결과 없음이다")
    func stopsOnRepeatedCursor() async {
        let (store, _) = makeStore()
        store.send(.submit("시계공"))
        #expect(await waitUntil { pages.calls.waitingCount == 1 })
        pages.calls.resolve(.success(StoryPage(items: [], nextCursor: "c1")))
        #expect(await waitUntil { pages.calls.waitingCount == 1 && pages.requests.count == 2 })
        pages.calls.resolve(.success(StoryPage(items: [], nextCursor: "c1")))
        #expect(await waitUntil { store.state.content == .empty })
        #expect(pages.requests.count == 2)
    }

    @Test("검색어 길이는 서버처럼 UTF-16 단위로 센다")
    func countsUTF16() {
        #expect(StorySearchStore.isSearchable("😀"))
        #expect(!StorySearchStore.isSearchable("가"))
        let emoji = String(repeating: "😀", count: 60)
        #expect(StorySearchScreen.clamped(emoji).utf16.count == 100)
        #expect(StorySearchScreen.clamped(emoji + "가").count == 50)
        #expect(StorySearchScreen.clamped("시계공") == "시계공")
    }

    @Test("결과 타일을 누르면 section search로 기록하고 상세를 연다")
    func tapOpensStory() async throws {
        let (store, effects) = makeStore()
        store.send(.storyTapped(storyId: "s3", position: 2))
        #expect(await waitUntil { effects.received == [.openStory(storyId: "s3")] })
        let clicked = try #require(analytics.events.last)
        #expect(clicked.properties["section"] == .string("search"))
    }

    @Test("작성자 차단이 바뀌면 같은 검색어로 다시 찾고 검색 전이면 요청하지 않는다")
    func searchesAgainWhenAuthorBlocksChange() async {
        let (store, _) = makeStore()
        #expect(await waitUntil { store.state.featuredGenres.count == 2 })
        // 검색 전에 처리한 변경은 요청을 만들지 않습니다. 신호 대신 Intent로 보내 첫 검색보다 먼저 처리되게 합니다.
        store.send(.authorBlocksChanged)
        store.send(.submit("시계공"))
        #expect(await waitUntil { pages.calls.waitingCount == 1 })
        pages.calls.resolve(.success(page(1...2, next: "c1")))
        #expect(await waitUntil { store.state.content == .grid })
        #expect(pages.requests.count == 1)
        recents.clear()

        authorBlocks.notify()
        #expect(await waitUntil { store.state.content == .loading && store.state.items.isEmpty })
        #expect(await waitUntil { pages.calls.waitingCount == 1 })
        #expect(pages.requests.count == 2)
        #expect(pages.requests.last == .init(query: "시계공", cursor: nil))
        #expect(recents.terms.isEmpty)
        pages.calls.resolve(.success(page(3...3, next: nil)))
        #expect(await waitUntil { store.state.items.map(\.id) == ["s3"] })
    }
}

@MainActor
@Suite("최근 검색어")
struct RecentStorySearchesTests {
    @Test("최신순으로 최대 10개를 남기고 같은 검색어는 맨 앞으로 옮기며 다시 읽어도 같다")
    func keepsLatestTen() {
        let defaults = makeDefaults()
        let recents = RecentStorySearches(defaults: defaults)
        for index in 1...11 { recents.add("검색\(index)") }
        recents.add(" 검색5 ")
        #expect(recents.terms.first == "검색5")
        #expect(recents.terms.count == 10)
        #expect(!recents.terms.contains("검색1"))
        #expect(RecentStorySearches(defaults: defaults).terms == recents.terms)
        #expect(defaults.array(forKey: "recent_story_searches") as? [String] == recents.terms)
    }

    @Test("문자열 배열이 아닌 값은 빈 목록으로 읽고 모두 지우면 키를 없앤다")
    func toleratesBadValue() {
        let defaults = makeDefaults()
        defaults.set("깨진 값", forKey: "recent_story_searches")
        let recents = RecentStorySearches(defaults: defaults)
        #expect(recents.terms.isEmpty)
        recents.add("시계공")
        recents.clear()
        #expect(defaults.object(forKey: "recent_story_searches") == nil)
    }
}
