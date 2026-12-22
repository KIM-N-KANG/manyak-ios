import Foundation
import ManyakTesting
import Testing

@testable import ManyakCommon
@testable import ManyakHome

@MainActor
@Suite("홈 Store")
struct HomeStoreTests {
    private let analytics = AnalyticsLog()
    private let sections = FakeHomeSections()
    private let clock = ManualClock()
    private let authorBlocks = AuthorBlockChanges()

    private func makeStore() -> (HomeStore, CollectedEffects<HomeEffect>) {
        let store = HomeStore(sections: sections, authorBlocks: authorBlocks, analytics: analytics, clock: clock)
        return (store, CollectedEffects(store.effects()))
    }

    @Test("처음 보이면 한 번 읽고 카드가 없는 섹션을 빼며 다시 보여도 다시 읽지 않는다")
    func loadsOnce() async {
        let (store, _) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { sections.calls.waitingCount == 1 && store.state.content == .loading })
        sections.calls.resolve(
            .success([
                section(0, stories: [story(1)]), section(1, stories: []), section(2, stories: [story(2), story(1)]),
            ])
        )
        #expect(await waitUntil { store.state.content == .sections })
        #expect(store.state.sections.map(\.name) == ["섹션0", "섹션2"])
        // 같은 스토리가 여러 섹션에 있으면 섹션마다 둡니다.
        #expect(store.state.sections.last?.stories.map(\.id) == ["s2", "s1"])
        store.send(.appeared)
        #expect(await waitUntil { store.runningTaskCount == 1 })
        #expect(sections.calls.callCount == 1)
        #expect(analytics.names == ["client_storyList_viewed"])
    }

    @Test("모든 섹션이 비면 빈 홈이다")
    func emptyHome() async {
        let (store, _) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { sections.calls.waitingCount == 1 })
        sections.calls.resolve(.success([section(0, stories: [])]))
        #expect(await waitUntil { store.state.content == .empty })
    }

    @Test("첫 조회 실패는 실패 화면과 기록이고 다시 시도로 다시 읽는다")
    func firstFailure() async {
        let (store, _) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { sections.calls.waitingCount == 1 })
        sections.calls.resolve(.failure(.network))
        #expect(await waitUntil { store.state.content == .failed })
        #expect(analytics.names.last == "client_storyList_loadError_shown")
        store.send(.retry)
        #expect(await waitUntil { sections.calls.waitingCount == 1 && store.state.content == .loading })
        sections.calls.resolve(.success([section(0, stories: [story(1)])]))
        #expect(await waitUntil { store.state.content == .sections })
    }

    @Test("새로고침 실패는 보던 섹션을 두고 토스트로 알리며 요청 끝남을 센다")
    func refreshFailure() async {
        let (store, effects) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { sections.calls.waitingCount == 1 })
        sections.calls.resolve(.success([section(0, stories: [story(1)])]))
        #expect(await waitUntil { store.state.loadCompletions == 1 })
        store.send(.pullToRefresh)
        #expect(await waitUntil { sections.calls.waitingCount == 1 })
        sections.calls.resolve(.failure(.network))
        #expect(await waitUntil { effects.received == [.refreshFailed] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.loadCompletions == 2)
        #expect(store.state.sections.count == 1)
        // 보던 가로 줄 위치도 그대로 둡니다.
        #expect(store.state.refreshes == 0)
        #expect(!analytics.names.contains("client_storyList_loadError_shown"))
    }

    @Test("새로고침 성공은 받은 섹션으로 바꾸고 가로 줄을 첫 카드로 되돌릴 횟수를 올린다")
    func refreshSuccess() async {
        let (store, effects) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { sections.calls.waitingCount == 1 })
        sections.calls.resolve(.success([section(0, stories: [story(1)])]))
        #expect(await waitUntil { store.state.loadCompletions == 1 })
        #expect(store.state.refreshes == 0)
        store.send(.pullToRefresh)
        #expect(await waitUntil { sections.calls.waitingCount == 1 })
        sections.calls.resolve(.success([section(1, stories: [story(2)])]))
        #expect(await waitUntil { store.state.loadCompletions == 2 })
        #expect(store.state.refreshes == 1)
        #expect(store.state.sections.map(\.name) == ["섹션1"])
        #expect(effects.received.isEmpty)
    }

    @Test("가로 줄 되돌림 횟수는 새로고침으로 섹션을 받을 때만 오르고 첫 조회와 새로고침 실패는 두지 않는다")
    func refreshesOnlyCountRefreshSuccess() {
        let first = HomeStore.reduce(HomeState(), .loaded([section(0, stories: [story(1)])]))
        #expect(first.refreshes == 0)
        let refreshed = HomeStore.reduce(first, .refreshed([section(1, stories: [story(2)]), section(2, stories: [])]))
        #expect(refreshed.refreshes == 1)
        #expect(refreshed.sections.map(\.name) == ["섹션1"])
        #expect(refreshed.content == .sections)
        #expect(refreshed.loadCompletions == 2)
        let failed = HomeStore.reduce(refreshed, .refreshFinished)
        #expect(failed.refreshes == 1)
        #expect(failed.sections == refreshed.sections)
        #expect(failed.loadCompletions == 3)
    }

    @Test("카드를 누르면 섹션 안 순번과 section original로 기록하고 상세를 연다")
    func tapRecordsPosition() async throws {
        let (store, effects) = makeStore()
        store.send(.storyTapped(storyId: "s2", position: 1))
        #expect(await waitUntil { effects.received == [.openStory(storyId: "s2")] })
        let event = try #require(analytics.events.last)
        #expect(event.properties == ["story_id": .string("s2"), "position": .int(1), "section": .string("original")])
    }

    @Test("노출은 섹션마다 세고 같은 섹션의 같은 카드는 30초 안에 다시 세지 않는다")
    func impressionsPerSection() async {
        let (store, _) = makeStore()
        store.send(.storyImpressed(sectionId: "a", storyId: "s1", position: 0))
        store.send(.storyImpressed(sectionId: "a", storyId: "s1", position: 0))
        store.send(.storyImpressed(sectionId: "b", storyId: "s1", position: 2))
        #expect(await waitUntil { analytics.events.count == 2 })
        #expect(
            analytics.events.map(\.properties) == [
                ["story_id": .string("s1"), "position": .int(0), "section": .string("original")],
                ["story_id": .string("s1"), "position": .int(2), "section": .string("original")],
            ]
        )
        clock.advance(by: .seconds(31))
        store.send(.storyImpressed(sectionId: "a", storyId: "s1", position: 0))
        #expect(await waitUntil { analytics.events.count == 3 })
        #expect(Set(analytics.names) == ["client_storyList_storyCard_impressed"])
    }

    @Test("한글 소개는 글자 사이에 줄을 바꿀 자리를 두고 영문 단어는 그대로 둔다")
    func characterWrapping() {
        let zwsp = "\u{200B}"
        #expect(HomeStoryCard.characterWrapped("첫 만남") == ["첫", " ", "만", "남"].joined(separator: zwsp))
        #expect(HomeStoryCard.characterWrapped("AI 비서") == "AI \(zwsp)비\(zwsp)서")
        #expect(HomeStoryCard.characterWrapped("") == "")
    }

    @Test("카드는 제목, 오리지널, 소개, 장르와 턴 수를 한 문장으로 읽는다")
    func cardAccessibilityLabel() {
        let card = story(1, isOriginal: true)
        let label = HomeStoryCard.accessibilityLabel(card)
        #expect(label.hasPrefix("\(StoryTile.accessibilityLabel(card)), 소개1, 판타지, "))
        #expect(label.count > StoryTile.accessibilityLabel(card).count + "소개1, 판타지, ".count)
    }

    @Test("기본 섹션은 id가 없어 이름과 순번으로 가른다")
    func defaultSectionIdentity() throws {
        let json = #"{"sections":[{"id":null,"name":"인기 스토리","items":[]},{"id":"abc","name":"신작","items":[]}]}"#
        let decoded = try JSONDecoder().decode(StoryHomeDTO.self, from: Data(json.utf8)).entity
        #expect(decoded.map(\.id) == ["default/0/인기 스토리", "abc"])
    }

    @Test("작성자 차단이 바뀌면 보던 섹션을 비우고 다시 읽으며 받던 조회의 늦은 응답은 버린다")
    func reloadsWhenAuthorBlocksChange() async {
        let (store, _) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { sections.calls.waitingCount == 1 })
        sections.calls.resolve(.success([section(0, stories: [story(1)])]))
        #expect(await waitUntil { store.state.content == .sections })
        store.send(.pullToRefresh)
        #expect(await waitUntil { sections.calls.callCount == 2 && sections.calls.waitingCount == 1 })

        authorBlocks.notify()
        #expect(await waitUntil { store.state.content == .loading && store.state.sections.isEmpty })
        #expect(await waitUntil { sections.calls.callCount == 3 && sections.calls.waitingCount == 1 })
        sections.calls.resolve(.success([section(0, stories: [story(2)])]))
        #expect(await waitUntil { store.state.sections.first?.stories.map(\.id) == ["s2"] })
    }

    @Test("작성자 차단 뒤 다시 읽지 못하면 비우기 전 섹션으로 되돌리지 않고 실패 화면을 보인다")
    func failedReloadAfterAuthorBlock() async {
        let (store, _) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { sections.calls.waitingCount == 1 })
        sections.calls.resolve(.success([section(0, stories: [story(1)])]))
        #expect(await waitUntil { store.state.content == .sections })

        authorBlocks.notify()
        #expect(await waitUntil { sections.calls.callCount == 2 && sections.calls.waitingCount == 1 })
        sections.calls.resolve(.failure(.network))
        #expect(await waitUntil { store.state.content == .failed })
        #expect(store.state.sections.isEmpty)
    }
}
