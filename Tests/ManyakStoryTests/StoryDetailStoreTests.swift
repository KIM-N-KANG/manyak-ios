import Foundation
import ManyakNetwork
import ManyakTesting
import Testing

@testable import ManyakCommon
@testable import ManyakStory

@MainActor
@Suite("스토리 상세 Store")
struct StoryDetailStoreTests {
    private let analytics = AnalyticsLog()
    private let details = FakeStoryDetails()

    private func makeStore() -> StoryDetailStore {
        StoryDetailStore(storyId: "story-1", details: details, analytics: analytics)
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
        #expect(await waitUntil { !store.hasRunningTasks })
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
