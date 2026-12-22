import Foundation
import ManyakNetwork
import ManyakReport
import ManyakTesting
import Testing

@testable import ManyakCommon
@testable import ManyakStory

@MainActor
@Suite("스토리 상세 Store")
struct StoryDetailStoreTests {
    private let analytics = AnalyticsLog()
    private let details = FakeStoryDetails()
    private let likes = FakeLikes()
    private let deletion = FakeDeletion()
    private let clock = ManualClock()
    private let personas = FakePersonas(personas: [persona(1), persona(2)])
    private let chats = FakeChats()

    private func makeStore() -> StoryDetailStore {
        StoryDetailStore(
            storyId: "story-1",
            details: details,
            likes: likes,
            deletion: deletion,
            authorBlocks: FakeAuthorBlocks(),
            reports: StoryReportSubmitter(
                reports: FakeReports(),
                analytics: analytics,
                crashes: analytics,
                showToast: { _ in }
            ),
            personas: personas,
            chats: chats,
            analytics: analytics,
            clock: clock,
            isMember: { true }
        )
    }

    private func loaded(
        _ story: StoryDetail = detail()
    ) async -> (StoryDetailStore, CollectedEffects<StoryDetailEffect>) {
        let store = makeStore()
        let effects = CollectedEffects(store.effects())
        store.send(.appeared)
        _ = await waitUntil { details.calls.waitingCount == 1 }
        details.calls.resolve(.success(story))
        _ = await waitUntil { store.state.content == .detail }
        return (store, effects)
    }

    @Test("좋아요는 응답 전에 상태와 수를 바꾸고 실패하면 이전 값으로 돌리며 알린다")
    func likeIsOptimistic() async {
        let (store, effects) = await loaded()
        store.send(.toggleLike)
        #expect(await waitUntil { store.state.detail?.isLiked == true })
        // 낙관 반영과 잠금은 한 Event라 어느 한쪽만 보이는 순간이 없습니다.
        #expect(store.state.detail?.likeCount == 3)
        #expect(store.state.isTogglingLike)
        #expect(await waitUntil { likes.calls.waitingCount == 1 })
        likes.calls.resolve(.failure(.network))
        // Effect와 Event는 서로 다른 통로라 알림이 먼저 닿아도 state는 아직일 수 있습니다.
        #expect(await waitUntil { store.state.detail?.isLiked == false })
        #expect(store.state.detail?.likeCount == 2)
        #expect(!store.state.isTogglingLike)
        #expect(await waitUntil { effects.received == [.likeFailed] })
        #expect(likes.requests == [true])
    }

    @Test("요청 중과 응답 뒤 0.5초 동안 다시 누르면 무시하고 그 뒤에는 반대로 보낸다")
    func likeCooldown() async {
        let (store, _) = await loaded()
        store.send(.toggleLike)
        #expect(await waitUntil { likes.calls.waitingCount == 1 })
        store.send(.toggleLike)
        likes.calls.resolve(.success(()))
        #expect(await waitUntil { !store.state.isTogglingLike && clock.pendingSleepCount == 1 })
        store.send(.toggleLike)
        await handled(store)
        clock.advance(by: .milliseconds(250))
        store.send(.toggleLike)
        await handled(store)
        #expect(clock.pendingSleepCount == 1)
        clock.advance(by: .milliseconds(300))
        #expect(await waitUntil { store.runningTaskCount == 1 })
        #expect(likes.requests == [true])

        store.send(.toggleLike)
        #expect(await waitUntil { likes.calls.waitingCount == 1 })
        #expect(likes.requests == [true, false])
        #expect(store.state.detail?.isLiked == false)
    }

    /// 앞서 보낸 Intent가 처리됐는지 확인하는 장벽입니다. Intent는 순서대로 처리되므로 뒤에 보낸 시트 행 펼침이 반영되면
    /// 그 앞 Intent도 처리가 끝났습니다. 펼친 행이 없을 때 씁니다.
    private func handled(_ store: StoryDetailStore) async {
        store.send(.toggleSheetRow(.persona))
        _ = await waitUntil { store.state.expandedSheetRow == .persona }
        store.send(.toggleSheetRow(.persona))
        _ = await waitUntil { store.state.expandedSheetRow == nil }
    }

    @Test("시트의 채팅 시작은 고른 시작 상황과 페르소나로 하나만 만들고 시트를 닫은 뒤 채팅방을 연다")
    func startsChatOnce() async {
        let (store, effects) = await loaded()
        #expect(await waitUntil { store.state.personas.count == 2 })
        store.send(.openStartSheet)
        store.send(.selectPersona("p2"))
        store.send(.selectStartSetting(id: "set-2"))
        store.send(.startChat)
        store.send(.startChat)
        #expect(await waitUntil { chats.calls.waitingCount == 1 && store.state.isStartingChat })
        store.send(.closeStartSheet)
        await handled(store)
        #expect(store.state.isStartSheetPresented)
        chats.calls.resolve(.success("chat-1"))
        #expect(await waitUntil { effects.received == [.openChat(chatId: "chat-1")] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(!store.state.isStartSheetPresented)
        #expect(chats.requests == [.init(storyId: "story-1", startSettingId: "set-2", personaId: "p2")])
        #expect(analytics.names.contains("client_storyDetail_chatStartButton_clicked"))
        // 잠금은 채팅방에서 돌아와 다시 보일 때 풉니다.
        #expect(store.state.isStartingChat)
        store.send(.appeared)
        #expect(await waitUntil { !store.state.isStartingChat })
        #expect(store.state.selectedPersona?.id == "p2")
    }

    @Test("시트는 한 번에 한 행만 펼치고 고르면 접는다")
    func expandsOneRow() async {
        let (store, _) = await loaded()
        store.send(.openStartSheet)
        store.send(.toggleSheetRow(.persona))
        #expect(await waitUntil { store.state.expandedSheetRow == .persona })
        store.send(.toggleSheetRow(.startSetting))
        #expect(await waitUntil { store.state.expandedSheetRow == .startSetting })
        store.send(.selectStartSetting(id: "set-2"))
        #expect(
            await waitUntil { store.state.expandedSheetRow == nil && store.state.selectedStartSettingId == "set-2" }
        )
        store.send(.toggleSheetRow(.persona))
        store.send(.selectPersona("p1"))
        #expect(await waitUntil { store.state.expandedSheetRow == nil && store.state.selectedPersona?.id == "p1" })
    }

    @Test("생성 중 외부 진입은 결과를 기다리지 않고 시트를 닫는다")
    func externalEntryCancelsStart() async {
        let (store, effects) = await loaded()
        store.send(.openStartSheet)
        store.send(.startChat)
        #expect(await waitUntil { chats.calls.waitingCount == 1 })
        store.send(.dismissForExternalEntry)
        #expect(await waitUntil { !store.state.isStartSheetPresented && !store.state.isStartingChat })
        #expect(await waitUntil { chats.calls.waitingCount == 0 })
        #expect(effects.received.isEmpty)
    }

    @Test("채팅 생성이 실패하면 시트와 선택을 두고 알린다")
    func chatStartFailureKeepsSheet() async {
        let (store, effects) = await loaded()
        store.send(.openStartSheet)
        store.send(.startChat)
        #expect(await waitUntil { chats.calls.waitingCount == 1 })
        chats.calls.resolve(.failure(.network))
        #expect(await waitUntil { effects.received == [.chatStartFailed] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.isStartSheetPresented)
        #expect(!store.state.isStartingChat)
        #expect(chats.requests.first?.personaId == nil)
    }

    @Test("시트에서 페르소나 생성으로 떠나면 시트를 닫고 돌아오면 다시 열며 그 상세에서 만든 페르소나를 고른다")
    func reopensSheetAfterCreate() async {
        let (store, effects) = await loaded()
        store.send(.openStartSheet)
        store.send(.createPersona)
        #expect(await waitUntil { effects.received == [.openPersonaCreate] && !store.state.isStartSheetPresented })
        personas.personas = [persona(1), persona(2), persona(3)]
        personas.createdPersona = CreatedPersona(storyId: "story-1", personaId: "p3")
        store.send(.appeared)
        #expect(await waitUntil { store.state.isStartSheetPresented && store.state.selectedPersona?.id == "p3" })
    }

    @Test("다른 스토리에서 만든 페르소나는 미리 고르지 않고 지운 페르소나는 기본 주인공으로 바뀐다")
    func personaFallbacks() async {
        let (store, _) = await loaded()
        personas.createdPersona = CreatedPersona(storyId: "story-other", personaId: "p2")
        store.send(.selectPersona("p1"))
        #expect(await waitUntil { store.state.selectedPersona?.id == "p1" })
        personas.personas = [persona(2)]
        #expect(await waitUntil { store.state.personas.count == 1 })
        #expect(store.state.selectedPersona == nil)
    }

    @Test("페르소나가 10개면 생성으로 가지 않고 상한을 알리며 누른 것은 기록한다")
    func personaLimit() async {
        personas.personas = (1...Persona.maxCount).map { persona($0) }
        let (store, effects) = await loaded()
        #expect(await waitUntil { store.state.personas.count == Persona.maxCount })
        store.send(.createPersona)
        #expect(await waitUntil { effects.received == [.personaLimitReached] })
        #expect(analytics.names.contains("client_storyDetail_personaCreateButton_clicked"))
    }

    @Test("좋아요 요청 중에 화면이 다시 보여도 다시 읽지 않는다")
    func noReloadWhileLiking() async {
        let (store, _) = await loaded()
        store.send(.toggleLike)
        #expect(await waitUntil { likes.calls.waitingCount == 1 })
        store.send(.appeared)
        await handled(store)
        #expect(details.calls.waitingCount == 0)
        #expect(details.calls.callCount == 1)
    }

    @Test("다시 읽는 중에 좋아요를 누르면 그 읽기를 멈춰 늦은 응답이 낙관 값을 덮지 않는다")
    func likeCancelsReload() async {
        let (store, _) = await loaded()
        store.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        store.send(.toggleLike)
        #expect(await waitUntil { likes.calls.waitingCount == 1 && details.calls.waitingCount == 0 })
        #expect(!details.calls.resolve(.success(detail(isLiked: false, likeCount: 2))))
        #expect(store.state.detail?.isLiked == true)
    }

    @Test("외부 진입은 확인창과 이미지 뷰어를 닫는다")
    func externalEntryDismisses() async {
        let (store, _) = await loaded(detail(isOwner: true))
        store.send(.chooseOption(.delete))
        #expect(await waitUntil { store.state.isDeleteConfirmPresented })
        store.send(.openThumbnail)
        #expect(await waitUntil { store.state.imageViewerURL != nil })
        store.send(.dismissForExternalEntry)
        #expect(await waitUntil { !store.state.isDeleteConfirmPresented && store.state.imageViewerURL == nil })
    }

    @Test("내가 만든 스토리는 좋아요를 보내지 않는다")
    func ownerCannotLike() async {
        let (store, _) = await loaded(detail(isOwner: true))
        #expect(!store.state.canLike)
        store.send(.toggleLike)
        store.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        #expect(likes.requests.isEmpty)
    }

    @Test("메뉴 항목은 바로 동작하고 소유자는 신고를, 소유자가 아니면 수정과 삭제를 하지 않는다")
    func optionsForOwnerOnly() async {
        #expect(StoryDetailOptions.options(for: detail(isOwner: true)).map(\.id) == [.edit, .delete])
        #expect(StoryDetailOptions.options(for: detail()).map(\.id) == [.report, .blockAuthor])
        // 수정하기와 삭제하기는 한 묶음입니다.
        #expect(StoryDetailOptions.options(for: detail(isOwner: true)).map(\.group.title) == ["관리", "관리"])

        let (store, effects) = await loaded(detail(isOwner: true))
        store.send(.chooseOption(.report))
        store.send(.chooseOption(.edit))
        #expect(await waitUntil { effects.received == [.openEdit(storyId: "story-1")] })
        #expect(!store.state.report.isPresented)

        let (other, otherEffects) = await loaded(detail(isOwner: false))
        other.send(.chooseOption(.delete))
        other.send(.chooseOption(.edit))
        other.send(.chooseOption(.report))
        #expect(await waitUntil { other.state.report.isPresented })
        #expect(!other.state.isDeleteConfirmPresented)
        #expect(otherEffects.received.isEmpty)
    }

    @Test("삭제는 확인 뒤 보내고 성공하면 기록하고 알리며 실패하면 확인창을 닫고 알린다")
    func deletes() async {
        let (store, effects) = await loaded(detail(isOwner: true))
        store.send(.chooseOption(.delete))
        #expect(await waitUntil { store.state.isDeleteConfirmPresented })
        store.send(.confirmDelete)
        #expect(await waitUntil { deletion.calls.waitingCount == 1 && store.state.isDeleting })
        deletion.calls.resolve(.failure(.network))
        #expect(await waitUntil { effects.received == [.deleteFailed] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(!store.state.isDeleteConfirmPresented)
        #expect(!store.state.isDeleting)

        store.send(.chooseOption(.delete))
        store.send(.confirmDelete)
        #expect(await waitUntil { deletion.calls.waitingCount == 1 })
        // 삭제 중에 고른 메뉴 항목은 무시합니다.
        store.send(.chooseOption(.edit))
        store.send(.chooseOption(.report))
        deletion.calls.resolve(.success(()))
        #expect(await waitUntil { effects.received == [.deleteFailed, .deleted] })
        #expect(!store.state.report.isPresented)
        #expect(analytics.names.last == "client_storyDetail_story_deleted")
    }

    @Test("처음 보이면 골격과 함께 읽고 첫 시작 상황을 고르며 진입은 한 번만 기록한다")
    func firstLoad() async {
        let store = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 && store.state.isLoading })
        details.calls.resolve(.success(detail()))
        #expect(await waitUntil { store.state.content == .detail })
        #expect(store.state.selectedStartSetting?.id == "set-1")
        #expect(analytics.names == ["client_storyDetail_viewed"])
    }

    @Test("위 화면에서 돌아오면 골격 없이 다시 읽고 고른 시작 상황을 둔다")
    func silentRefresh() async {
        let store = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(detail()))
        #expect(await waitUntil { store.state.content == .detail })
        store.send(.selectStartSetting(id: "set-2"))
        #expect(await waitUntil { store.state.selectedStartSettingId == "set-2" })

        store.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        #expect(!store.state.isLoading)
        details.calls.resolve(.success(detail(turnCount: 9)))
        #expect(await waitUntil { store.state.detail?.turnCount == 9 })
        #expect(store.state.selectedStartSettingId == "set-2")
        #expect(analytics.names.filter { $0 == "client_storyDetail_viewed" }.count == 1)
    }

    @Test("고른 시작 상황이 다시 읽은 상세에서 사라지면 첫 시작 상황으로 바꾼다")
    func fallsBackToFirstSetting() async {
        let store = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(detail()))
        #expect(await waitUntil { store.state.content == .detail })
        store.send(.selectStartSetting(id: "set-2"))
        #expect(await waitUntil { store.state.selectedStartSettingId == "set-2" })
        store.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(
            .success(
                detail(settings: [StoryDetail.StartSetting(id: "set-3", name: "새", startSituation: "", endings: [])])
            )
        )
        #expect(await waitUntil { store.state.selectedStartSettingId == "set-3" })
    }

    @Test("404는 다시 시도 없는 찾을 수 없음이고 그 밖의 실패는 다시 시도할 수 있다")
    func classifiesErrors() async {
        let notFound = makeStore()
        notFound.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.failure(.server(status: 404, code: "NOT_FOUND", requestId: nil)))
        #expect(await waitUntil { notFound.state.content == .notFound })

        let failed = makeStore()
        failed.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.failure(.network))
        #expect(await waitUntil { failed.state.content == .failed })
        failed.send(.retry)
        #expect(await waitUntil { details.calls.waitingCount == 1 && failed.state.content == .loading })
        details.calls.resolve(.success(detail()))
        #expect(await waitUntil { failed.state.content == .detail })
    }

    @Test("본문이 있는 다시 읽기가 실패하면 본문을 두고 알리지 않는다")
    func keepsDetailOnRefreshFailure() async {
        let store = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(detail()))
        #expect(await waitUntil { store.state.content == .detail })
        store.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.failure(.network))
        #expect(await waitUntil { store.runningTaskCount == 1 })
        #expect(store.state.content == .detail)
    }

    @Test("표지와 인물 이미지는 뷰어로 열고 인물 이미지만 기록하며 허용 밖 주소와 상세에 없는 그림은 열지 않는다")
    func opensImages() async throws {
        let store = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(detail()))
        #expect(await waitUntil { store.state.content == .detail })

        store.send(.openThumbnail)
        #expect(await waitUntil { store.state.imageViewerURL?.absoluteString == "https://cdn.example.com/cover.webp" })
        store.send(.closeImageViewer)
        store.send(.openImage(try #require(URL(string: sceneURL))))
        #expect(await waitUntil { store.state.imageViewerURL?.absoluteString == sceneURL })
        store.send(.openImage(try #require(URL(string: characterURL))))
        #expect(await waitUntil { store.state.imageViewerURL?.absoluteString == characterURL })
        store.send(.closeImageViewer)
        store.send(.openImage(try #require(URL(string: "https://evil.example.com/characters/originals/a.webp"))))
        store.send(.openImage(try #require(URL(string: "https://cdn.manyak.app/characters/originals/other.webp"))))
        #expect(await waitUntil { store.state.imageViewerURL == nil })
        #expect(
            analytics.names == [
                "client_storyDetail_viewed", "client_storyDetail_thumbnail_clicked",
                "client_storyDetail_characterImage_clicked",
            ]
        )
    }

    @Test("다시 읽은 상세에서 열린 그림이 사라지면 뷰어를 닫는다")
    func closesViewerWhenImageGone() async throws {
        let store = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(detail()))
        #expect(await waitUntil { store.state.content == .detail })
        store.send(.openImage(try #require(URL(string: characterURL))))
        #expect(await waitUntil { store.state.imageViewerURL != nil })
        store.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(detail(characters: [])))
        #expect(await waitUntil { store.state.imageViewerURL == nil })
    }
}

@Suite("상세 응답 변환")
struct StoryDetailDTOTests {
    @Test("빈 값은 없는 값으로, 이름 없는 인물과 빈 엔딩은 빼고 생성일은 한국 날짜로 읽는다")
    func normalizes() throws {
        let json = #"""
            {"id":"s1","title":"제목","description":"  ","genres":["판타지",""],"thumbnailUrl":"",
             "createdAt":"2026-11-29T16:30:00.123456Z","reachedEndings":["왕좌"," "],
             "startSettings":[{"id":"a","name":"첫","startSituation":"설명","endings":[{"name":"끝"},{"name":""}]}],
             "characters":[{"name":"서린","imageUrl":" "},{"name":" "}],"isOwner":true,"visibility":"PRIVATE"}
            """#
        let story = try ServerJSON.makeDecoder().decode(StoryDetailDTO.self, from: Data(json.utf8)).entity
        #expect(story.description == nil)
        #expect(story.genres == ["판타지"])
        #expect(story.thumbnailURL == nil)
        #expect(story.createdDate == "2026-11-30")
        #expect(story.reachedEndings == ["왕좌"])
        #expect(story.startSettings.first?.endings == ["끝"])
        #expect(story.characters.map(\.name) == ["서린"])
        #expect(story.characters.first?.imageURL == nil)
        #expect(story.isOwner)
        #expect(story.visibility == .private)
        #expect(story.likeCount == 0)

        let broken = #"{"id":"s2","createdAt":"어제"}"#
        #expect(
            try ServerJSON.makeDecoder().decode(StoryDetailDTO.self, from: Data(broken.utf8)).entity.createdDate == nil
        )
    }
}
