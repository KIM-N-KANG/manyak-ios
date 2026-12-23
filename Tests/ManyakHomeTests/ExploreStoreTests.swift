import Foundation
import ManyakTesting
import Testing

@testable import ManyakCommon
@testable import ManyakHome

@MainActor
@Suite("탐색 Store")
struct ExploreStoreTests {
    private let analytics = AnalyticsLog()
    private let clock = ManualClock()
    private let authorBlocks = AuthorBlockChanges()

    private func makeStore(_ pages: FakeExplorePages) -> (ExploreStore, CollectedEffects<ExploreEffect>) {
        let store = ExploreStore(pages: pages, authorBlocks: authorBlocks, analytics: analytics, clock: clock)
        return (store, CollectedEffects(store.effects()))
    }

    @Test("처음 들어오면 커서 없이 첫 페이지를 받고 같은 진입 번호로는 다시 받지 않는다")
    func firstEntryLoadsOnce() async {
        let pages = FakeExplorePages()
        let (store, _) = makeStore(pages)
        #expect(store.state.content == .loading)

        store.send(.entered(0))
        #expect(await waitUntil { pages.calls.waitingCount == 1 })
        pages.calls.resolve(.success(page(1...4, next: "c1")))
        #expect(await waitUntil { store.state.content == .grid && store.state.items.count == 4 })
        #expect(store.state.order == 1)

        store.send(.entered(0))
        #expect(await waitUntil { store.runningTaskCount == 1 })
        #expect(pages.cursors == [nil])
    }

    @Test("새 진입 번호는 보던 목록을 골격으로 바꾸지 않고 새 순서가 오면 바꿔 순서 번호를 올린다")
    func newEntryReshuffles() async {
        let pages = FakeExplorePages()
        let (store, _) = makeStore(pages)
        store.send(.entered(0))
        #expect(await waitUntil { pages.calls.waitingCount == 1 })
        pages.calls.resolve(.success(page(1...4, next: "c1")))
        #expect(await waitUntil { store.state.order == 1 })

        store.send(.entered(1))
        #expect(await waitUntil { pages.calls.waitingCount == 1 })
        #expect(store.state.content == .grid)
        #expect(store.state.items.map(\.id) == ["s1", "s2", "s3", "s4"])
        pages.calls.resolve(.success(page(5...6, next: nil)))
        #expect(await waitUntil { store.state.order == 2 })
        #expect(store.state.items.map(\.id) == ["s5", "s6"])
        #expect(pages.cursors == [nil, nil])
    }

    @Test("새 진입의 새 순서를 받지 못하면 알리지 않고 보던 목록을 둔다")
    func newEntryFailureKeepsList() async {
        let pages = FakeExplorePages()
        let (store, effects) = makeStore(pages)
        store.send(.entered(0))
        #expect(await waitUntil { pages.calls.waitingCount == 1 })
        pages.calls.resolve(.success(page(1...2, next: nil)))
        #expect(await waitUntil { store.state.order == 1 })

        store.send(.entered(1))
        #expect(await waitUntil { pages.calls.waitingCount == 1 })
        pages.calls.resolve(.failure(.network))
        #expect(await waitUntil { store.state.firstPage == .failed })
        #expect(store.state.content == .grid)
        #expect(store.state.items.count == 2)
        #expect(store.state.order == 1)
        #expect(effects.received.isEmpty)
    }

    @Test("끝 두 줄 앞에 닿으면 받은 커서로 다음 페이지를 잇고 먼저 받은 같은 스토리는 다시 넣지 않는다")
    func loadsMoreNearEnd() async {
        let pages = FakeExplorePages()
        let (store, _) = makeStore(pages)
        store.send(.entered(0))
        #expect(await waitUntil { pages.calls.waitingCount == 1 })
        pages.calls.resolve(.success(page(1...6, next: "c1")))
        #expect(await waitUntil { store.state.items.count == 6 })

        store.send(.itemAppeared(index: 1))
        #expect(await waitUntil { store.runningTaskCount == 1 })
        #expect(pages.calls.callCount == 1)

        store.send(.itemAppeared(index: 2))
        #expect(await waitUntil { pages.calls.waitingCount == 1 && store.state.trailingSkeletonCount == 4 })
        pages.calls.resolve(.success(StoryPage(items: [story(6), story(7)], nextCursor: nil)))
        #expect(await waitUntil { store.state.items.count == 7 })
        #expect(store.state.items.map(\.id).suffix(2) == ["s6", "s7"])
        #expect(pages.cursors == [nil, "c1"])
        #expect(store.state.trailingSkeletonCount == 0)

        store.send(.itemAppeared(index: 6))
        #expect(await waitUntil { store.runningTaskCount == 1 })
        #expect(pages.calls.callCount == 2)
    }

    @Test("마지막 줄이 한 칸만 차 있으면 다음 페이지 골격은 다섯 칸이다")
    func skeletonFillsOddRow() {
        var state = ExploreState()
        state.items = (1...5).map { story($0) }
        state.more = .loading
        #expect(state.trailingSkeletonCount == 5)
        state.items = (1...4).map { story($0) }
        #expect(state.trailingSkeletonCount == 4)
        state.more = .failed
        #expect(state.trailingSkeletonCount == 0)
    }

    @Test("다음 페이지가 실패하면 목록을 두고 자동으로 다시 받지 않으며 끝의 다시 시도가 같은 커서로 받는다")
    func moreFailureStopsUntilRetry() async {
        let pages = FakeExplorePages()
        let (store, _) = makeStore(pages)
        store.send(.entered(0))
        #expect(await waitUntil { pages.calls.waitingCount == 1 })
        pages.calls.resolve(.success(page(1...4, next: "c1")))
        #expect(await waitUntil { store.state.items.count == 4 })

        store.send(.itemAppeared(index: 3))
        #expect(await waitUntil { pages.calls.waitingCount == 1 })
        pages.calls.resolve(.failure(.network))
        #expect(await waitUntil { store.state.more == .failed })

        store.send(.itemAppeared(index: 3))
        #expect(await waitUntil { store.runningTaskCount == 1 })
        #expect(pages.calls.callCount == 2)
        #expect(store.state.items.count == 4)

        store.send(.retryMore)
        #expect(await waitUntil { pages.calls.waitingCount == 1 && store.state.more == .loading })
        pages.calls.resolve(.success(page(5...6, next: nil)))
        #expect(await waitUntil { store.state.items.count == 6 && store.state.more == .idle })
        #expect(pages.cursors == [nil, "c1", "c1"])
    }

    @Test("새 순서를 받기 시작하면 받던 다음 페이지를 취소하고 그 결과를 쓰지 않는다")
    func reshuffleCancelsMore() async {
        let pages = FakeExplorePages()
        let (store, _) = makeStore(pages)
        store.send(.entered(0))
        #expect(await waitUntil { pages.calls.waitingCount == 1 })
        pages.calls.resolve(.success(page(1...4, next: "c1")))
        #expect(await waitUntil { store.state.items.count == 4 })
        store.send(.itemAppeared(index: 3))
        #expect(await waitUntil { pages.calls.waitingCount == 1 && store.state.more == .loading })

        store.send(.pullToRefresh)
        #expect(await waitUntil { pages.calls.callCount == 3 && pages.calls.waitingCount == 1 })
        #expect(store.state.more == .idle)
        #expect(store.state.items.count == 4)
        pages.calls.resolve(.success(page(10...11, next: nil)))
        #expect(await waitUntil { store.state.order == 2 })
        #expect(store.state.items.map(\.id) == ["s10", "s11"])
    }

    @Test("첫 페이지 실패는 실패 화면이고 다시 시도가 처음부터 받는다")
    func firstFailureRetries() async {
        let pages = FakeExplorePages()
        let (store, _) = makeStore(pages)
        store.send(.entered(0))
        #expect(await waitUntil { pages.calls.waitingCount == 1 })
        pages.calls.resolve(.failure(.network))
        #expect(await waitUntil { store.state.content == .failed })

        store.send(.retry)
        #expect(await waitUntil { pages.calls.waitingCount == 1 && store.state.content == .loading })
        pages.calls.resolve(.success(StoryPage(items: [], nextCursor: nil)))
        #expect(await waitUntil { store.state.content == .empty })
    }

    @Test("당겨서 새로고침이 실패하면 보던 목록을 두고 실패를 알린 뒤 요청 끝남을 센다")
    func refreshFailureKeepsList() async {
        let pages = FakeExplorePages()
        let (store, effects) = makeStore(pages)
        store.send(.entered(0))
        #expect(await waitUntil { pages.calls.waitingCount == 1 })
        pages.calls.resolve(.success(page(1...2, next: nil)))
        #expect(await waitUntil { store.state.firstPageCompletions == 1 })

        store.send(.pullToRefresh)
        #expect(await waitUntil { pages.calls.waitingCount == 1 })
        pages.calls.resolve(.failure(.network))
        #expect(await waitUntil { effects.received == [.refreshFailed] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.firstPageCompletions == 2)
        #expect(store.state.content == .grid)
        #expect(store.state.items.count == 2)
        #expect(store.state.order == 1)
    }

    @Test("칸을 누르면 순번과 함께 기록하고 상세를 열며 같은 칸의 노출은 30초 안에 다시 세지 않는다")
    func tapAndImpression() async throws {
        let pages = FakeExplorePages()
        let (store, effects) = makeStore(pages)
        store.send(.entered(0))
        #expect(await waitUntil { pages.calls.waitingCount == 1 })
        pages.calls.resolve(.success(page(1...2, next: nil)))
        #expect(await waitUntil { store.state.items.count == 2 })

        store.send(.storyTapped(storyId: "s2", position: 1))
        #expect(await waitUntil { effects.received == [.openStory(storyId: "s2")] })
        let clicked = try #require(analytics.events.last)
        #expect(clicked.name == "client_storyList_storyCard_clicked")
        #expect(clicked.properties == ["story_id": .string("s2"), "position": .int(1), "section": .string("explore")])

        store.send(.storyImpressed(storyId: "s1", position: 0))
        store.send(.storyImpressed(storyId: "s1", position: 0))
        #expect(await waitUntil { analytics.names.count == 2 })
        clock.advance(by: .seconds(31))
        store.send(.storyImpressed(storyId: "s1", position: 0))
        #expect(await waitUntil { analytics.names.count == 3 })
        #expect(analytics.names.suffix(2) == Array(repeating: "client_storyList_storyCard_impressed", count: 2))
    }

    @Test("작성자 차단이 바뀌면 받던 다음 페이지를 버리고 목록을 비운 뒤 새 순서를 받는다")
    func reloadsWhenAuthorBlocksChange() async {
        let pages = FakeExplorePages()
        let (store, effects) = makeStore(pages)
        store.send(.entered(0))
        #expect(await waitUntil { pages.calls.waitingCount == 1 })
        pages.calls.resolve(.success(page(1...4, next: "c1")))
        #expect(await waitUntil { store.state.order == 1 })
        store.send(.itemAppeared(index: 3))
        #expect(await waitUntil { pages.cursors == [nil, "c1"] && pages.calls.waitingCount == 1 })

        authorBlocks.notify()
        #expect(await waitUntil { store.state.content == .loading && store.state.items.isEmpty })
        #expect(await waitUntil { pages.cursors == [nil, "c1", nil] && pages.calls.waitingCount == 1 })
        pages.calls.resolve(.success(page(5...6, next: nil)))
        #expect(await waitUntil { store.state.items.map(\.id) == ["s5", "s6"] })

        authorBlocks.notify()
        #expect(await waitUntil { pages.calls.callCount == 4 && pages.calls.waitingCount == 1 })
        pages.calls.resolve(.failure(.network))
        #expect(await waitUntil { store.state.content == .failed })
        #expect(effects.received.isEmpty)
    }
}

@Suite("목록 카드 변환")
struct StorySummaryDTOTests {
    @Test("빈 작성자, 빈 표지와 빈 장르는 없는 값으로 바꾸고 빠진 필드는 기본값으로 읽는다")
    func normalizesBlanks() throws {
        let json = #"""
            {"items":[{"id":"s1","title":"제목","thumbnailUrlSm":" ","genres":["판타지"," "],"author":{"nickname":" "}}],
             "nextCursor":""}
            """#
        let page = try JSONDecoder().decode(StoryPageDTO.self, from: Data(json.utf8)).entity
        let story = try #require(page.items.first)
        #expect(story.thumbnailURL == nil)
        #expect(story.genres == ["판타지"])
        #expect(story.authorNickname == nil)
        #expect(story.oneLineIntro == "")
        #expect(story.turnCount == 0)
        #expect(!story.isOriginal)
        #expect(page.nextCursor == nil)
    }
}
