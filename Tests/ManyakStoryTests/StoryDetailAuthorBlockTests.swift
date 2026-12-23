import ManyakReport
import ManyakTesting
import Testing

@testable import ManyakCommon
@testable import ManyakStory

@MainActor
@Suite("스토리 상세 Store의 작성자 차단")
struct StoryDetailAuthorBlockTests {
    private let details = FakeStoryDetails()
    private let blocks = FakeAuthorBlocks()
    private let chats = FakeChats()

    private static let authorBlocked = DomainError.server(status: 404, code: "AUTHOR_BLOCKED", requestId: nil)

    private func makeStore() -> (StoryDetailStore, CollectedEffects<StoryDetailEffect>) {
        let analytics = AnalyticsLog()
        let store = StoryDetailStore(
            storyId: "story-1",
            details: details,
            likes: FakeLikes(),
            deletion: FakeDeletion(),
            authorBlocks: blocks,
            reports: StoryReportSubmitter(
                reports: FakeReports(),
                analytics: analytics,
                crashes: analytics,
                showToast: { _ in }
            ),
            personas: FakePersonas(),
            chats: chats,
            analytics: analytics,
            clock: ManualClock(),
            isMember: { true }
        )
        return (store, CollectedEffects(store.effects()))
    }

    private func opened(
        _ result: DomainResult<StoryDetail>
    ) async -> (StoryDetailStore, CollectedEffects<StoryDetailEffect>) {
        let (store, effects) = makeStore()
        store.send(.appeared)
        _ = await waitUntil { details.calls.waitingCount == 1 }
        details.calls.resolve(result)
        _ = await waitUntil { store.state.content != .loading }
        return (store, effects)
    }

    @Test("차단하기는 작성자가 있는 남의 스토리에서 신고하기 바로 아래에만 있다")
    func options() {
        #expect(StoryDetailOptions.options(for: detail()).map(\.id) == [.report, .blockAuthor])
        #expect(StoryDetailOptions.options(for: detail(authorNickname: nil)).map(\.id) == [.report])
        #expect(StoryDetailOptions.options(for: detail(isOwner: true)).map(\.id) == [.edit, .delete])
    }

    @Test("취소하면 요청하지 않고, 확인하면 연타해도 한 번 보내 성공하면 잠근 채 나간다")
    func blocksOnce() async {
        let (store, effects) = await opened(.success(detail()))
        store.send(.chooseOption(.blockAuthor))
        #expect(await waitUntil { store.state.isBlockAuthorConfirmPresented })
        store.send(.cancelBlockAuthor)
        #expect(await waitUntil { !store.state.isBlockAuthorConfirmPresented })
        #expect(blocks.requests.isEmpty)

        store.send(.chooseOption(.blockAuthor))
        store.send(.confirmBlockAuthor)
        store.send(.confirmBlockAuthor)
        #expect(await waitUntil { store.state.isLeaving && blocks.calls.waitingCount == 1 })
        // 요청 중에는 다른 동작을 받지 않습니다.
        store.send(.chooseOption(.report))
        store.send(.toggleSheetRow(.persona))
        #expect(await waitUntil { store.state.expandedSheetRow == .persona })
        #expect(store.state.report == StoryReportState())

        blocks.calls.resolve(.success(()))
        #expect(await waitUntil { effects.received == [.authorBlocked] })
        #expect(store.state.isLeaving)
        #expect(blocks.requests == [.block("story-1")])
    }

    @Test(
        "차단하지 못하면 상세를 두고 잠금을 풀며 차단할 수 없는 작성자는 따로 알린다",
        arguments: [
            (
                DomainError.server(status: 400, code: "AUTHOR_NOT_BLOCKABLE", requestId: nil),
                StoryDetailEffect.authorNotBlockable
            ),
            (.server(status: 400, code: "CANNOT_BLOCK_SELF", requestId: nil), .blockAuthorFailed),
            (.network, .blockAuthorFailed),
        ]
    )
    func blockFailure(error: DomainError, effect: StoryDetailEffect) async {
        let (store, effects) = await opened(.success(detail()))
        store.send(.chooseOption(.blockAuthor))
        store.send(.confirmBlockAuthor)
        #expect(await waitUntil { blocks.calls.waitingCount == 1 })
        blocks.calls.resolve(.failure(error))
        #expect(await waitUntil { effects.received == [effect] && !store.state.isLeaving })
        #expect(!store.state.isBlockAuthorConfirmPresented)
        #expect(store.state.content == .detail)
    }

    @Test("차단이 진행 중이던 다시 읽기를 멈췄으면 차단하지 못한 뒤 다시 읽고, 요청 중에는 시작 시트와 좋아요를 받지 않는다")
    func blockFailureResumesReload() async {
        let (store, effects) = await opened(.success(detail()))
        #expect(await waitUntil { store.runningTaskCount == 1 })
        store.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        store.send(.chooseOption(.blockAuthor))
        store.send(.confirmBlockAuthor)
        #expect(await waitUntil { store.state.isLeaving && blocks.calls.waitingCount == 1 })
        #expect(await waitUntil { details.calls.waitingCount == 0 })
        store.send(.openStartSheet)
        store.send(.toggleLike)
        store.send(.toggleSheetRow(.persona))
        #expect(await waitUntil { store.state.expandedSheetRow == .persona })
        #expect(!store.state.isStartSheetPresented)
        #expect(!store.state.isTogglingLike)

        blocks.calls.resolve(.failure(.network))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(detail(turnCount: 9)))
        #expect(await waitUntil { store.state.detail?.turnCount == 9 })
        #expect(effects.received == [.blockAuthorFailed])
    }

    @Test("차단한 작성자의 스토리는 없는 스토리와 구분하고 해제하면 같은 상세를 다시 읽는다")
    func unblocks() async {
        let (store, effects) = await opened(.failure(Self.authorBlocked))
        #expect(store.state.content == .authorBlocked)

        store.send(.unblockAuthor)
        store.send(.unblockAuthor)
        #expect(await waitUntil { store.state.isUnblockingAuthor && blocks.calls.waitingCount == 1 })
        blocks.calls.resolve(.failure(.network))
        #expect(await waitUntil { effects.received == [.unblockAuthorFailed] && !store.state.isUnblockingAuthor })
        #expect(store.state.content == .authorBlocked)

        #expect(await waitUntil { store.runningTaskCount == 1 })
        store.send(.unblockAuthor)
        #expect(await waitUntil { blocks.calls.waitingCount == 1 })
        blocks.calls.resolve(.success(()))
        #expect(await waitUntil { store.state.content == .loading && details.calls.waitingCount == 1 })
        #expect(!store.state.isUnblockingAuthor)
        details.calls.resolve(.success(detail()))
        #expect(await waitUntil { store.state.content == .detail })
        #expect(effects.received == [.unblockAuthorFailed, .authorUnblocked])
        #expect(blocks.requests == [.unblock("story-1"), .unblock("story-1")])
    }

    @Test("코드가 다른 404는 없는 스토리다")
    func otherNotFound() async {
        let (store, _) = await opened(.failure(.server(status: 404, code: "NOT_FOUND", requestId: nil)))
        #expect(store.state.content == .notFound)
    }

    @Test("돌아와 조용히 다시 읽다가 차단된 것을 알면 시트를 닫고 안내로 바꾸며 다른 실패는 본문을 둔다")
    func silentReloadFindsBlock() async {
        let (store, _) = await opened(.success(detail()))
        store.send(.openStartSheet)
        #expect(await waitUntil { store.state.isStartSheetPresented })
        store.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.failure(.network))
        #expect(await waitUntil { store.runningTaskCount == 1 })
        #expect(store.state.content == .detail)

        store.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.failure(Self.authorBlocked))
        #expect(await waitUntil { store.state.content == .authorBlocked })
        #expect(!store.state.isStartSheetPresented)
    }

    @Test("차단한 작성자의 스토리로 새 채팅을 시작하지 못하면 이유를 알린다")
    func chatStartAuthorBlocked() async {
        let (store, effects) = await opened(.success(detail()))
        store.send(.openStartSheet)
        store.send(.startChat)
        #expect(await waitUntil { chats.calls.waitingCount == 1 })
        chats.calls.resolve(.failure(Self.authorBlocked))
        #expect(await waitUntil { effects.received == [.chatStartAuthorBlocked] && !store.state.isStartingChat })
    }
}
