import Foundation
import ManyakCommon
import ManyakNetwork
import ManyakReport
import ManyakTesting
import Synchronization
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
    private let listChanges = ChatListChanges()

    private func loaded(_ chats: [ChatSummary]) async -> (ChatListStore, CollectedEffects<ChatListEffect>) {
        let store = ChatListStore(
            source: source,
            changes: listChanges,
            options: listOptions(),
            analytics: analytics,
            clock: clock
        )
        let effects = CollectedEffects(store.effects())
        store.send(.appeared)
        _ = await waitUntil { source.calls.waitingCount == 1 }
        source.calls.resolve(.success(chats))
        _ = await waitUntil { store.state.load == .loaded }
        return (store, effects)
    }

    @Test("처음 보이면 골격 뒤 서버 순서 그대로 카드를 두고 사라지지 않은 채 다시 보이면 읽지 않는다")
    func firstAppearLoadsOnce() async {
        let store = ChatListStore(
            source: source,
            changes: listChanges,
            options: listOptions(),
            analytics: analytics,
            clock: clock
        )
        store.send(.appeared)
        #expect(await waitUntil { source.calls.waitingCount == 1 })
        // 조회 호출은 처음 보임이 앞서 보낸 골격 Event가 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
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
        let store = ChatListStore(
            source: source,
            changes: listChanges,
            options: listOptions(),
            analytics: analytics,
            clock: clock
        )
        store.send(.appeared)
        _ = await waitUntil { source.calls.waitingCount == 1 }
        source.calls.resolve(.failure(.network))
        #expect(await waitUntil { store.state.content == .failed })
        #expect(analytics.names.contains("client_chatList_loadError_shown"))

        store.send(.retry)
        #expect(await waitUntil { source.calls.waitingCount == 1 })
        // 조회 호출은 다시 시도가 앞서 보낸 골격 Event가 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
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

/// 카드 옵션 의존입니다. 옵션을 쓰지 않는 테스트는 요청이 오지 않습니다.
@MainActor
func listOptions(
    _ actions: FakeChatMenuActions = FakeChatMenuActions(),
    reports: FakeStoryReports = FakeStoryReports(),
    webURL: URL? = URL(string: "https://manyak.app")
) -> ChatListOptionServices {
    ChatListOptionServices(
        actions: actions,
        reports: StoryReportSubmitter(
            reports: reports,
            analytics: AnalyticsLog(),
            crashes: NoCrashes(),
            showToast: { _ in }
        ),
        webURL: webURL
    )
}

@MainActor
@Suite("채팅 목록 카드 옵션")
struct ChatListOptionsTests {
    private let analytics = AnalyticsLog()
    private let source = FakeChatList()
    private let actions = FakeChatMenuActions()

    private func loaded(
        _ chats: [ChatSummary],
        webURL: URL? = URL(string: "https://manyak.app")
    ) async -> (ChatListStore, CollectedEffects<ChatListEffect>) {
        let store = ChatListStore(
            source: source,
            changes: ChatListChanges(),
            options: listOptions(actions, webURL: webURL),
            analytics: analytics,
            clock: ManualClock()
        )
        let effects = CollectedEffects(store.effects())
        store.send(.appeared)
        _ = await waitUntil { source.calls.waitingCount == 1 }
        source.calls.resolve(.success(chats))
        _ = await waitUntil { store.state.load == .loaded }
        return (store, effects)
    }

    @Test("삭제를 확정하면 알림창을 닫고 그 카드만 잠근 뒤 성공하면 카드를 빼고 알린다")
    func deleteRemovesCard() async {
        let chats = [chatSummary("a"), chatSummary("b")]
        let (store, effects) = await loaded(chats)
        store.send(.optionsOpened(chatId: "a"))
        store.send(.requestDelete(chats[0]))
        #expect(await waitUntil { store.state.pendingDelete == chats[0] })
        // 알림창이 닫히며 보내는 취소가 확정보다 먼저 와도 연 카드를 지웁니다.
        store.send(.cancelDelete)
        store.send(.confirmDelete(chats[0]))
        #expect(await waitUntil { actions.deletes.waitingCount == 1 })
        // 요청이 먼저 닿고 잠금 Event는 그 뒤에 반영될 수 있어 반영을 기다립니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.pendingDelete == nil)
        #expect(store.state.deletingChatId == "a")
        // 지우는 동안에는 다른 카드의 삭제도 받지 않습니다.
        store.send(.requestDelete(chats[1]))
        await store.awaitDispatchedEvents()
        #expect(store.state.pendingDelete == nil)

        actions.deletes.resolve(.success(()))
        #expect(await waitUntil { store.state.chats.map(\.id) == ["b"] })
        #expect(store.state.deletingChatId == nil)
        #expect(await waitUntil { effects.received == [.deleted] })
        #expect(analytics.names.contains("client_chatList_chatOptions_opened"))
        #expect(analytics.names.last == "client_chatList_chat_deleted")
    }

    @Test("삭제가 실패하면 카드를 두고 잠금을 풀며 알린다")
    func deleteFailureKeepsCard() async {
        let chats = [chatSummary("a")]
        let (store, effects) = await loaded(chats)
        store.send(.confirmDelete(chats[0]))
        _ = await waitUntil { actions.deletes.waitingCount == 1 }
        actions.deletes.resolve(.failure(.network))
        #expect(await waitUntil { effects.received == [.deleteFailed] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.chats == chats)
        #expect(store.state.deletingChatId == nil)
        #expect(!analytics.names.contains("client_chatList_chat_deleted"))
    }

    @Test("공유는 누른 카드의 제목과 턴 수로 글을 만들고 발급 중에는 다시 받지 않는다")
    func shareMessage() async {
        let deleted = chatSummary("a", title: nil, turns: 0)
        let (store, effects) = await loaded([deleted, chatSummary("b", turns: 3)])
        store.send(.share(deleted))
        #expect(await waitUntil { actions.shares.waitingCount == 1 })
        await store.awaitDispatchedEvents()
        #expect(store.state.isSharing)
        store.send(.share(deleted))
        await store.awaitDispatchedEvents()
        #expect(actions.shares.callCount == 1)
        actions.shares.resolve(.success("s1"))
        let link = "https://manyak.app/share/s1"
        let title = ChatText.deletedStory
        let expected = ChatShareMessage(
            title: title,
            text: ChatText.shareMessage(storyTitle: title, turnCount: 0, link: link)
        )
        #expect(await waitUntil { effects.received == [.share(expected)] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(!store.state.isSharing)
        #expect(analytics.names.last == "client_chat_shareButton_clicked")
    }

    @Test("공유 발급이 실패하거나 웹 주소가 없으면 실패를 알린다")
    func shareFailure() async {
        let chat = chatSummary("a")
        let (store, effects) = await loaded([chat], webURL: nil)
        store.send(.share(chat))
        _ = await waitUntil { actions.shares.waitingCount == 1 }
        actions.shares.resolve(.success("s1"))
        #expect(await waitUntil { effects.received == [.shareFailed] })
    }

    @Test("신고는 참조 스토리가 있는 카드만 시트를 연다")
    func reportNeedsStory() async {
        let (store, _) = await loaded([chatSummary("a", title: nil), chatSummary("b")])
        store.send(.openReport(chatSummary("a", title: nil)))
        await store.awaitDispatchedEvents()
        #expect(!store.state.report.isPresented)
        store.send(.openReport(chatSummary("b")))
        #expect(await waitUntil { store.state.report.isPresented })
    }

    @Test("참조 스토리가 없으면 옵션에서 신고를 빼고 공유 중에는 공유를, 지우는 중에는 삭제를 비활성으로 둔다")
    func optionItems() {
        #expect(ChatListCardOption.items(for: chatSummary("a")) == [.share, .report, .delete])
        #expect(ChatListCardOption.items(for: chatSummary("a", title: nil)) == [.share, .delete])
        let sharing = ChatListCardOption.options(for: chatSummary("a"), isSharing: true, isDeleting: false)
        #expect(sharing.map(\.isDisabled) == [true, false, false])
        #expect(sharing.last?.isDestructive == true)
        let deleting = ChatListCardOption.options(for: chatSummary("a"), isSharing: false, isDeleting: true)
        #expect(deleting.map(\.isDisabled) == [false, false, true])
        // 공유는 채팅 묶음, 신고와 삭제는 관리 묶음입니다.
        #expect(deleting.map(\.group.title) == ["채팅", "관리", "관리"])
    }

    @Test("왼쪽으로 밀면 삭제를 화면 끝에 두고 참조 스토리가 있으면 그 옆에 신고를 둔다")
    func swipeItems() {
        // 끝까지 밀면 첫 항목이 실행되므로 첫 항목은 늘 삭제입니다.
        #expect(ChatListCardOption.trailingSwipe(for: chatSummary("a")) == [.delete, .report])
        #expect(ChatListCardOption.trailingSwipe(for: chatSummary("a", title: nil)) == [.delete])
    }

    @Test("채팅 메뉴는 새 채팅과 공유를 채팅 묶음, 신고와 삭제를 관리 묶음에 둔다")
    func menuGroups() {
        let options = ChatMenuItem.options(hasStory: true, menu: ChatMenuState(), isForking: false)
        #expect(options.map(\.id) == [.newChat, .share, .report, .delete])
        #expect(options.map(\.group.title) == ["채팅", "채팅", "관리", "관리"])
    }

    @Test("공유 발급 중에 목록을 떠나면 발급을 버리고 공유 시트를 띄우지 않는다")
    func shareDroppedOnDisappear() async {
        let chat = chatSummary("a")
        let (store, effects) = await loaded([chat])
        store.send(.share(chat))
        #expect(await waitUntil { actions.shares.waitingCount == 1 })
        store.send(.disappeared)
        #expect(await waitUntil { !store.state.isSharing })
        actions.shares.resolve(.success("s1"))
        await store.awaitDispatchedEvents()
        #expect(effects.received.isEmpty)
        // 돌아와서 다시 누르면 새로 발급합니다.
        store.send(.appeared)
        store.send(.share(chat))
        #expect(await waitUntil { actions.shares.callCount == 2 })
    }
}

@MainActor
@Suite("채팅 목록 갱신")
struct ChatListRefreshTests {
    private let analytics = AnalyticsLog()
    private let source = FakeChatList()
    private let listChanges = ChatListChanges()

    private func loaded(_ chats: [ChatSummary]) async -> (ChatListStore, CollectedEffects<ChatListEffect>) {
        let store = ChatListStore(
            source: source,
            changes: listChanges,
            options: listOptions(),
            analytics: analytics,
            clock: ManualClock()
        )
        let effects = CollectedEffects(store.effects())
        store.send(.appeared)
        _ = await waitUntil { source.calls.waitingCount == 1 }
        source.calls.resolve(.success(chats))
        _ = await waitUntil { store.state.load == .loaded }
        return (store, effects)
    }

    @Test("가려진 동안 변경 신호를 받으면 조용히 다시 읽어 새 활동순으로 바꾼다")
    func signalWhileHidden() async {
        let (store, effects) = await loaded([chatSummary("a"), chatSummary("b")])
        store.send(.disappeared)
        await store.awaitDispatchedEvents()
        listChanges.notify()
        #expect(await waitUntil { source.calls.waitingCount == 1 })
        #expect(store.state.content == .list)
        source.calls.resolve(.success([chatSummary("b"), chatSummary("a")]))
        #expect(await waitUntil { store.state.chats.map(\.id) == ["b", "a"] })
        #expect(effects.received.isEmpty)
    }

    @Test("조용한 조회가 실패하면 안내 없이 기존 목록을 둔다")
    func silentFailureKeepsList() async {
        let chats = [chatSummary("a")]
        let (store, effects) = await loaded(chats)
        listChanges.notify()
        _ = await waitUntil { source.calls.waitingCount == 1 }
        source.calls.resolve(.failure(.network))
        _ = await waitUntil { !store.isRunning(ChatListStore.Work.load) }
        #expect(store.state.chats == chats)
        #expect(store.state.content == .list)
        #expect(effects.received.isEmpty)
        #expect(!analytics.names.contains("client_chatList_loadError_shown"))
    }

    @Test("다른 화면에서 돌아오면 조용히 다시 읽고 화면 기록은 처음 한 번만 보낸다")
    func reappearReloadsSilently() async {
        let (store, _) = await loaded([chatSummary("a")])
        store.send(.appeared)
        await store.awaitDispatchedEvents()
        #expect(source.calls.callCount == 1)
        store.send(.disappeared)
        store.send(.appeared)
        #expect(await waitUntil { source.calls.callCount == 2 })
        #expect(store.state.load == .loaded)
        #expect(analytics.names == ["client_chatList_viewed"])
    }

    @Test("보이는 동안 백그라운드에서 돌아오면 조용히 다시 읽고 가려져 있으면 읽지 않는다")
    func foregroundReturn() async {
        let (store, _) = await loaded([chatSummary("a")])
        store.send(.leftBackground)
        #expect(await waitUntil { source.calls.callCount == 2 })
        source.calls.resolve(.success([chatSummary("a")]))
        _ = await waitUntil { !store.isRunning(ChatListStore.Work.load) }

        store.send(.disappeared)
        store.send(.leftBackground)
        await store.awaitDispatchedEvents()
        #expect(source.calls.callCount == 2)
    }
}

@Suite("채팅 목록 변경 신호")
struct ChatListChangesTests {
    private let listChanges = ChatListChanges()

    /// 신호를 하나 받으면 `true`입니다. 받지 못하면 잠시 기다린 뒤 `false`입니다.
    private func signalled(_ changes: AsyncStream<Void>) async -> Bool {
        let received = Task {
            var iterator = changes.makeAsyncIterator()
            return await iterator.next() != nil
        }
        let timeout = Task {
            try? await Task.sleep(for: .milliseconds(300))
            received.cancel()
        }
        defer { timeout.cancel() }
        return await received.value
    }

    /// 같은 요청 계층으로 응답만 바꿔 가며 부릅니다. 대역이 먼저 해제되면 세션이 닫혀 요청이 실패합니다.
    private let response = ResponseBox()
    private let stub: HTTPStub

    init() {
        let response = response
        stub = HTTPStub { _ in response.value.withLock { $0 } }
    }

    private func api(_ status: Int, body: String = "{}") -> ChatRoomAPI {
        response.value.withLock { $0 = .json(body, status: status) }
        return ChatRoomAPI(client: makeAuthorizedClient(stub), listChanges: listChanges)
    }

    @Test("삭제는 204와 이미 없는 404에서 알리고 다른 실패에서는 알리지 않는다")
    func deletion() async throws {
        let changes = listChanges.changes()
        _ = try await api(204, body: "").deleteChat(id: "c1")
        #expect(await signalled(changes))
        let afterMissing = listChanges.changes()
        _ = try await api(404).deleteChat(id: "c1")
        #expect(await signalled(afterMissing))
        let afterFailure = listChanges.changes()
        _ = try await api(500).deleteChat(id: "c1")
        #expect(await !signalled(afterFailure))
    }

    @Test("포크와 새 채팅은 만든 방을 받았을 때만 알린다")
    func creation() async throws {
        let forked = listChanges.changes()
        _ = try await api(201, body: #"{"id":"c2"}"#).forkChat(chatId: "c1", turnId: 3)
        #expect(await signalled(forked))
        let failedFork = listChanges.changes()
        _ = try await api(404).forkChat(chatId: "c1", turnId: 3)
        #expect(await !signalled(failedFork))

        let started = listChanges.changes()
        response.value.withLock { $0 = .json(#"{"id":"c3"}"#, status: 201) }
        _ = try await ChatStartAPI(client: makeAuthorizedClient(stub), listChanges: listChanges)
            .startChat(storyId: "s1", startSettingId: nil, personaId: nil)
        #expect(await signalled(started))
    }

    @Test("생성 스트림은 completed로 끝났을 때만 알린다")
    func streamCompletion() async throws {
        func stream(_ text: String) async throws -> ChatStreamEnd {
            let stub = HTTPStub { _ in
                HTTPStub.Response(headers: ["Content-Type": "text/event-stream"], body: Data(text.utf8))
            }
            let api = ChatStreamAPI(client: makeAuthorizedClient(stub), clock: ManualClock(), listChanges: listChanges)
            let end = try await api.stream(chatId: "c1", .reconnect(generationId: "g")) { _ in }
            withExtendedLifetime(stub) {}
            return end
        }
        let completed = listChanges.changes()
        #expect(try await stream("event: completed\ndata: {}\n\n") == .completed)
        #expect(await signalled(completed))
        let failed = listChanges.changes()
        #expect(try await stream("event: error\ndata: {}\n\n") == .failed)
        #expect(await !signalled(failed))
    }
}

/// 대역이 돌려줄 응답입니다.
private final class ResponseBox: Sendable {
    let value = Mutex(HTTPStub.Response.json("{}"))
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
