import Foundation
import ManyakCommon
import ManyakNetwork
import ManyakTesting
import Testing

@testable import ManyakChat

/// 목록 조회 대역입니다. 결과는 `calls.resolve(_:)`로 줍니다.
final class FakeChatList: ChatListSource {
    let calls = PendingCalls<[ChatSummary]>()

    func myChats() async throws(CancellationError) -> DomainResult<[ChatSummary]> {
        try await calls.call()
    }
}

func chatSummary(_ id: String, title: String? = "0호선", preview: String? = "장면", turns: Int = 2) -> ChatSummary {
    ChatSummary(
        id: id,
        storyId: title == nil ? nil : "story-\(id)",
        storyTitle: title,
        thumbnailURL: nil,
        lastStoryPreview: preview,
        turnCount: turns,
        updatedAt: nil
    )
}

@MainActor
@Suite("채팅 목록")
struct ChatListStoreTests {
    private let analytics = AnalyticsLog()
    private let source = FakeChatList()
    private let clock = ManualClock()

    private func loaded(_ chats: [ChatSummary]) async -> (ChatListStore, CollectedEffects<ChatListEffect>) {
        let store = ChatListStore(source: source, analytics: analytics, clock: clock)
        let effects = CollectedEffects(store.effects())
        store.send(.appeared)
        _ = await waitUntil { source.calls.waitingCount == 1 }
        source.calls.resolve(.success(chats))
        _ = await waitUntil { store.state.load == .loaded }
        return (store, effects)
    }

    @Test("처음 보이면 골격 뒤 서버 순서 그대로 카드를 두고 다시 보여도 다시 읽지 않는다")
    func firstAppearLoadsOnce() async {
        let store = ChatListStore(source: source, analytics: analytics, clock: clock)
        store.send(.appeared)
        #expect(await waitUntil { source.calls.waitingCount == 1 })
        #expect(store.state.content == .loading)
        let chats = [chatSummary("b"), chatSummary("a", title: nil, preview: nil, turns: 0)]
        source.calls.resolve(.success(chats))
        #expect(await waitUntil { store.state.content == .list })
        #expect(store.state.chats == chats)

        store.send(.appeared)
        await store.awaitDispatchedEvents()
        #expect(source.calls.callCount == 1)
        #expect(analytics.names == ["client_chatList_viewed"])
    }

    @Test("첫 조회가 실패하면 오류 화면이고 다시 시도로 골격을 깐 뒤 빈 목록을 보인다")
    func blockingFailureAndRetry() async {
        let store = ChatListStore(source: source, analytics: analytics, clock: clock)
        store.send(.appeared)
        _ = await waitUntil { source.calls.waitingCount == 1 }
        source.calls.resolve(.failure(.network))
        #expect(await waitUntil { store.state.content == .failed })
        #expect(analytics.names.contains("client_chatList_loadError_shown"))

        store.send(.retry)
        #expect(await waitUntil { source.calls.waitingCount == 1 })
        #expect(store.state.content == .loading)
        source.calls.resolve(.success([]))
        #expect(await waitUntil { store.state.content == .empty })
    }

    @Test("당겨 새로고침이 실패하면 기존 목록을 두고 토스트를 띄우며 표시자를 끝낸다")
    func refreshFailureKeepsList() async {
        let chats = [chatSummary("a")]
        let (store, effects) = await loaded(chats)
        store.send(.pullToRefresh)
        _ = await waitUntil { source.calls.waitingCount == 1 }
        source.calls.resolve(.failure(.network))
        #expect(await waitUntil { store.state.finishedRefreshes == 1 })
        #expect(store.state.chats == chats)
        #expect(store.state.content == .list)
        #expect(await waitUntil { effects.received == [.refreshFailed] })
        #expect(!analytics.names.contains("client_chatList_loadError_shown"))
    }

    @Test("당겨 새로고침이 성공하면 새 활동순으로 바꾼다")
    func refreshReordersByActivity() async {
        let (store, effects) = await loaded([chatSummary("a"), chatSummary("b")])
        store.send(.pullToRefresh)
        _ = await waitUntil { source.calls.waitingCount == 1 }
        source.calls.resolve(.success([chatSummary("b"), chatSummary("a")]))
        #expect(await waitUntil { store.state.finishedRefreshes == 1 })
        #expect(store.state.chats.map(\.id) == ["b", "a"])
        #expect(effects.received.isEmpty)
    }

    @Test("조용한 조회가 진행 중일 때 당기면 그 조회를 끊고 새로고침으로 다시 읽는다")
    func refreshTakesOverSilentLoad() async {
        let (store, effects) = await loaded([chatSummary("a")])
        store.load(.silent)
        _ = await waitUntil { source.calls.waitingCount == 1 }
        store.send(.pullToRefresh)
        #expect(await waitUntil { source.calls.callCount == 3 && source.calls.waitingCount == 1 })
        source.calls.resolve(.failure(.network))
        #expect(await waitUntil { store.state.finishedRefreshes == 1 })
        #expect(await waitUntil { effects.received == [.refreshFailed] })
    }

    @Test("카드를 누르면 채팅방을 열고 같은 카드의 노출은 30초 안에 다시 세지 않는다")
    func openAndImpressions() async {
        let (store, effects) = await loaded([chatSummary("a"), chatSummary("b")])
        store.send(.cardShown(chatId: "b", position: 1))
        store.send(.cardShown(chatId: "b", position: 1))
        store.send(.open(chatId: "b", position: 1))
        #expect(await waitUntil { effects.received == [.openChat(chatId: "b")] })
        clock.advance(by: .seconds(31))
        store.send(.cardShown(chatId: "b", position: 1))
        #expect(
            await waitUntil {
                analytics.names == [
                    "client_chatList_viewed", "client_chatList_chatCard_impressed",
                    "client_chatList_chatCard_clicked", "client_chatList_chatCard_impressed",
                ]
            }
        )
    }

    @Test("첫 조회 결과를 받은 직후의 조용한 조회는 앞 조회의 종류를 이어받지 않는다")
    func finishedLoadIsNotInherited() async {
        let (store, _) = await loaded([chatSummary("a")])
        store.load(.silent)
        _ = await waitUntil { source.calls.waitingCount == 1 }
        #expect(store.state.load == .loaded)
        source.calls.resolve(.failure(.network))
        await store.awaitDispatchedEvents()
        _ = await waitUntil { !store.isRunning(ChatListStore.Work.load) }
        #expect(store.state.content == .list)
        #expect(!analytics.names.contains("client_chatList_loadError_shown"))
    }
}

@Suite("채팅 목록 응답")
struct ChatSummaryDTOTests {
    private func decode(_ json: String) throws -> [ChatSummary] {
        try ServerJSON.makeDecoder().decode([ChatSummaryDTO].self, from: Data(json.utf8)).compactMap(\.entity)
    }

    @Test("빈 제목과 미리보기는 없음으로, 틀린 시각은 시각만 빼고, ID가 없는 카드는 뺀다")
    func tolerantFields() throws {
        let chats = try decode(
            #"""
            [{"id":"c1","storyId":"s1","storyTitle":"  ","thumbnailUrlSm":"","lastStoryPreview":"","turnCount":0,
              "updatedAt":"어제"},
             {"id":"c2","storyId":"s2","storyTitle":"0호선","thumbnailUrlSm":"https://cdn.example/t.png",
              "lastStoryPreview":"장면","turnCount":1284,"updatedAt":"2026-06-12T12:10:00Z"},
             {"storyTitle":"ID 없음"}]
            """#
        )
        #expect(chats.map(\.id) == ["c1", "c2"])
        #expect(chats[0].storyTitle == nil && !chats[0].hasStory)
        #expect(chats[0].lastStoryPreview == nil && chats[0].thumbnailURL == nil && chats[0].updatedAt == nil)
        #expect(chats[1].hasStory && chats[1].turnCount == 1284)
        #expect(chats[1].updatedAt == Date(timeIntervalSince1970: 1_781_266_200))
    }
}
