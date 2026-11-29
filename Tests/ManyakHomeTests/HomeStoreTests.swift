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

    private func makeStore() -> (HomeStore, CollectedEffects<HomeEffect>) {
        let store = HomeStore(sections: sections, analytics: analytics, clock: ManualClock())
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
        #expect(await waitUntil { !store.hasRunningTasks })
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
        #expect(store.state.loadCompletions == 2)
        #expect(store.state.sections.count == 1)
        #expect(!analytics.names.contains("client_storyList_loadError_shown"))
    }

    @Test("카드를 누르면 섹션 안 순번과 section original로 기록하고 상세를 연다")
    func tapRecordsPosition() async throws {
        let (store, effects) = makeStore()
        store.send(.storyTapped(storyId: "s2", position: 1))
        #expect(await waitUntil { effects.received == [.openStory(storyId: "s2")] })
        let event = try #require(analytics.events.last)
        #expect(event.properties == ["story_id": .string("s2"), "position": .int(1), "section": .string("original")])
    }

    @Test("기본 섹션은 id가 없어 이름과 순번으로 가른다")
    func defaultSectionIdentity() throws {
        let json = #"{"sections":[{"id":null,"name":"인기 스토리","items":[]},{"id":"abc","name":"신작","items":[]}]}"#
        let decoded = try JSONDecoder().decode(StoryHomeDTO.self, from: Data(json.utf8)).entity
        #expect(decoded.map(\.id) == ["default/0/인기 스토리", "abc"])
    }
}
