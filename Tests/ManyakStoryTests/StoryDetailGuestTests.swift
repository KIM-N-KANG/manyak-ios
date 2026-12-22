import ManyakReport
import ManyakTesting
import Testing

@testable import ManyakCommon
@testable import ManyakStory

/// 게스트로 연 상세입니다.
@MainActor
@Suite("스토리 상세 Store의 게스트")
struct StoryDetailGuestTests {
    private let details = FakeStoryDetails()
    private let likes = FakeLikes()
    private let blocks = FakeAuthorBlocks()
    private let personas = FakePersonas(personas: [persona(1), persona(2)])
    private let member = MemberFlag(isMember: false)

    private func makeStore() -> StoryDetailStore {
        let analytics = AnalyticsLog()
        return StoryDetailStore(
            storyId: "story-1",
            details: details,
            likes: likes,
            deletion: FakeDeletion(),
            authorBlocks: blocks,
            reports: StoryReportSubmitter(
                reports: FakeReports(),
                analytics: analytics,
                crashes: analytics,
                showToast: { _ in }
            ),
            personas: personas,
            chats: FakeChats(),
            analytics: analytics,
            clock: ManualClock(),
            isMember: { [member] in member.isMember }
        )
    }

    private func loaded() async -> (StoryDetailStore, CollectedEffects<StoryDetailEffect>) {
        let store = makeStore()
        let effects = CollectedEffects(store.effects())
        store.send(.appeared)
        _ = await waitUntil { details.calls.waitingCount == 1 }
        details.calls.resolve(.success(detail()))
        _ = await waitUntil { store.state.content == .detail }
        return (store, effects)
    }

    @Test("게스트의 채팅 시작, 좋아요, 신고와 작성자 차단은 로그인을 요청하고 상태와 서버를 건드리지 않는다")
    func guestActionsRequireLogin() async {
        let (store, effects) = await loaded()
        store.send(.openStartSheet)
        #expect(await waitUntil { effects.received == [.loginRequired(opensStartSheet: true)] })
        store.send(.toggleLike)
        store.send(.chooseOption(.report))
        store.send(.chooseOption(.blockAuthor))
        #expect(await waitUntil { effects.received.count == 4 })
        #expect(effects.received.suffix(3) == Array(repeating: .loginRequired(opensStartSheet: false), count: 3))

        #expect(!store.state.isStartSheetPresented)
        #expect(store.state.report == StoryReportState())
        #expect(store.state.detail?.isLiked == false)
        #expect(!store.state.isBlockAuthorConfirmPresented)
        #expect(likes.requests.isEmpty)
        #expect(blocks.requests.isEmpty)
        #expect(personas.refreshCount == 0)
    }

    @Test("보는 동안 회원이 되면 본문을 둔 채 상세와 페르소나를 다시 읽고 시작 시트를 이어 열 수 있다")
    func reloadsAfterLogin() async {
        let (store, _) = await loaded()

        member.isMember = true
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        #expect(store.state.content == .detail)
        #expect(personas.refreshCount == 1)
        store.send(.openStartSheet)
        #expect(await waitUntil { store.state.isStartSheetPresented })

        details.calls.resolve(.success(detail(isLiked: true)))
        #expect(await waitUntil { store.state.detail?.isLiked == true })
        #expect(store.state.isStartSheetPresented)
        #expect(details.calls.callCount == 2)
    }

    @Test("회원이 되어 다시 읽는 중에 좋아요를 누르면 좋아요가 끝난 뒤 다시 읽는다")
    func likeDuringMemberReloadReloadsAgain() async {
        let (store, _) = await loaded()
        member.isMember = true
        #expect(await waitUntil { details.calls.waitingCount == 1 })

        store.send(.toggleLike)
        #expect(await waitUntil { likes.calls.waitingCount == 1 && details.calls.waitingCount == 0 })
        #expect(store.state.detail?.likeCount == detail().likeCount + 1)
        likes.calls.resolve(.success(()))
        #expect(await waitUntil { details.calls.callCount == 3 && details.calls.waitingCount == 1 })

        // 이미 좋아요한 자기 스토리였습니다. 게스트로 받은 값에 더한 개수를 서버 값으로 바로잡습니다.
        details.calls.resolve(.success(detail(isOwner: true, isLiked: true)))
        #expect(await waitUntil { store.state.detail?.isOwner == true })
        #expect(store.state.detail?.likeCount == detail().likeCount)
    }

    @Test("상세를 받지 못한 게스트가 회원이 되면 골격과 함께 다시 읽는다")
    func reloadsFailedDetailAfterLogin() async {
        let store = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.failure(.network))
        #expect(await waitUntil { store.state.content == .failed })

        member.isMember = true
        #expect(await waitUntil { store.state.content == .loading && details.calls.waitingCount == 1 })
        details.calls.resolve(.success(detail()))
        #expect(await waitUntil { store.state.content == .detail })
    }
}
