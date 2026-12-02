import Foundation
import ManyakTesting
import Testing

@testable import ManyakChat
@testable import ManyakCommon

@MainActor
@Suite("채팅방 이미지 뷰어")
struct ChatImageViewerStoreTests {
    private static let image = "https://cdn.manyak.app/characters/originals/a.webp"

    private let analytics = AnalyticsLog()
    private let details = FakeChatDetails()
    private let streams = FakeStreams()

    private func makeStore() -> ChatRoomStore {
        ChatRoomStore(
            chatId: "chat-1",
            details: details,
            models: FakeChatModels(),
            streams: streams,
            choices: FakeChoices(),
            preferences: FakeChatPreferences(choicesEnabled: false),
            trials: nil,
            credits: StubMemberCredit(),
            menu: ChatMenuFakes().services,
            analytics: analytics,
            clock: ManualClock()
        )
    }

    /// 방을 열고 한 번 보내 진행 조각에 인물 이미지가 들어온 뒤 그 이미지로 뷰어를 엽니다.
    private func viewingStreamedImage() async throws -> (ChatRoomStore, URL) {
        let store = makeStore()
        store.send(.appeared)
        _ = await waitUntil { details.calls.waitingCount == 1 }
        details.calls.resolve(.success(chatDetail(turns: [turn(1)])))
        _ = await waitUntil { store.state.content == .room }
        if let id = store.state.composer.blocks.last?.id { store.send(.composer(.editBlock(id: id, text: "문을 연다"))) }
        _ = await waitUntil { store.state.composer.hasInput }
        store.send(.send)
        _ = await waitUntil { streams.calls.waitingCount == 1 }
        await streams.emit(.started(generationId: "g1"))
        await streams.emit(.characterImage(name: "서린", url: Self.image))
        #expect(await waitUntil { store.state.generation?.pieces == [.image(name: "서린", url: Self.image)] })
        let url = try #require(URL(string: Self.image))
        store.send(.openImage(url, isCharacter: true))
        #expect(await waitUntil { store.state.imageViewerURL == url })
        return (store, url)
    }

    @Test("확정 전 진행 조각의 인물 이미지도 뷰어로 열고, 확정 본문에 그 그림이 있으면 뷰어를 그대로 둔다")
    func streamedImageStaysOpenThroughConfirmation() async throws {
        let (store, url) = try await viewingStreamedImage()
        #expect(analytics.names.contains("client_chat_characterImage_clicked"))
        await streams.emit(.token("서린: 안녕"))
        streams.calls.resolve(.success(.completed))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        let confirmed = ChatTurn(
            id: 2,
            userInput: "문을 연다",
            aiOutput: "[[\(Self.image)]]\n\n서린: 안녕",
            choices: [],
            reachedEnding: nil
        )
        details.calls.resolve(.success(chatDetail(turns: [turn(1), confirmed])))
        #expect(await waitUntil { !store.state.isGenerating && store.state.detail?.turns.count == 2 })
        #expect(store.state.imageViewerURL == url)
    }

    @Test("생성이 실패해 진행 조각이 사라지고 상세에도 그 그림이 없으면 뷰어를 닫는다")
    func streamedImageClosesWhenGenerationFails() async throws {
        let (store, _) = try await viewingStreamedImage()
        streams.calls.resolve(.success(.failed))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1)])))
        #expect(await waitUntil { !store.state.isGenerating })
        #expect(store.state.imageViewerURL == nil)
    }

    @Test("끊겨 처음부터 다시 받는 동안은 비운 진행 조각의 뷰어를 닫지 않고, 그 뒤 실패로 끝나면 닫는다")
    func streamedImageStaysOpenWhileRestarting() async throws {
        let (store, url) = try await viewingStreamedImage()
        streams.calls.resolve(.success(.dropped))
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        await streams.emit(.started(generationId: "g1"))
        #expect(await waitUntil { store.state.generation?.pieces == [] })
        #expect(store.state.imageViewerURL == url)
        streams.calls.resolve(.success(.failed))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1)])))
        #expect(await waitUntil { !store.state.isGenerating })
        #expect(store.state.imageViewerURL == nil)
    }

    @Test("다시 읽은 상세에서 그림이 사라지면 뷰어를 닫고, 남아 있으면 둔다")
    func reloadedDetailClosesMissingImage() throws {
        let url = try #require(URL(string: Self.image))
        let withImage = chatDetail(prologue: "[[\(Self.image)]]\n\n서린: 안녕")
        var state = ChatRoomState()
        state.detail = withImage
        state.imageViewerURL = url
        #expect(ChatRoomStore.reduce(state, .loaded(withImage)).imageViewerURL == url)
        #expect(ChatRoomStore.reduce(state, .loaded(chatDetail())).imageViewerURL == nil)
    }

    @Test("그림을 지운 Event 뒤에 늦게 반영된 뷰어 열기는 닫는다")
    func lateOpenAfterRemovalCloses() throws {
        let url = try #require(URL(string: Self.image))
        var state = ChatRoomState()
        state.detail = chatDetail()
        #expect(ChatRoomStore.reduce(state, .imageViewerChanged(url)).imageViewerURL == nil)
    }

    @Test("보이지 않는 그림은 진행 중이어도 뷰어로 열지 않고 세지 않는다")
    func unknownImageDoesNotOpen() async throws {
        let (store, url) = try await viewingStreamedImage()
        store.send(.closeImageViewer)
        #expect(await waitUntil { store.state.imageViewerURL == nil })
        let other = try #require(URL(string: "https://cdn.manyak.app/characters/originals/other.webp"))
        // Intent는 순서대로 처리하므로 뒤의 열기가 반영됐으면 앞의 열기는 이미 판정을 마쳤습니다.
        store.send(.openImage(other, isCharacter: true))
        store.send(.openImage(url, isCharacter: true))
        #expect(await waitUntil { store.state.imageViewerURL == url })
        #expect(analytics.names.filter { $0 == "client_chat_characterImage_clicked" }.count == 2)
    }
}
