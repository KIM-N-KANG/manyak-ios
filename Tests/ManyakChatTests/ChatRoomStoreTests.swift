import Foundation
import ManyakTesting
import Testing

@testable import ManyakChat
@testable import ManyakCommon

@MainActor
@Suite("채팅방 진입")
struct ChatRoomStoreTests {
    private let analytics = AnalyticsLog()
    private let details = FakeChatDetails()

    private func makeStore() -> ChatRoomStore {
        ChatRoomStore(
            chatId: "chat-1",
            details: details,
            streams: FakeStreams(),
            choices: FakeChoices(),
            preferences: FakeChatPreferences(choicesEnabled: false),
            trials: nil,
            analytics: analytics,
            clock: ManualClock()
        )
    }

    @Test("진입하면 상세를 읽어 AI 안내, 프롤로그, 턴 순서로 보이고 진입 이벤트를 한 번 보낸다")
    func loadsTranscriptInOrder() async {
        let store = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 && store.state.content == .loading })
        details.calls.resolve(.success(chatDetail(turns: [turn(1), turn(2, ending: "해피 엔딩")])))
        #expect(await waitUntil { store.state.content == .room })
        #expect(store.state.transcript.map(\.id) == ["notice", "prologue", "turn-1", "turn-2"])
        #expect(store.state.title == "스토리")
        store.send(.appeared)
        store.send(.retry)
        #expect(await waitUntil { !store.hasRunningTasks })
        #expect(details.calls.callCount == 1)
        #expect(analytics.names == ["client_chat_viewed"])
    }

    @Test("실패하면 오류 상태를 보이고 다시 시도는 실패 상태에서만 다시 읽는다")
    func retriesOnlyAfterFailure() async {
        let store = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.failure(.network))
        #expect(await waitUntil { store.state.content == .failed })
        store.send(.retry)
        #expect(await waitUntil { details.calls.waitingCount == 1 && store.state.content == .loading })
        store.send(.retry)
        details.calls.resolve(.success(chatDetail()))
        #expect(await waitUntil { store.state.content == .room })
        #expect(await waitUntil { !store.hasRunningTasks })
        #expect(details.calls.callCount == 2)
        #expect(
            analytics.names == [
                "client_chat_viewed", "client_chat_loadError_shown", "client_chat_retryButton_clicked",
            ]
        )
    }

    @Test("스토리가 지워졌거나 제목이 비면 헤더는 삭제된 스토리를 보이고 프롤로그가 비면 항목을 두지 않는다")
    func deletedStoryTitle() {
        var state = ChatRoomState(inputMode: .block)
        state.detail = chatDetail(prologue: "", storyTitle: nil)
        #expect(state.title == ChatText.deletedStory)
        // 턴이 없으면 처음 추천을 보입니다.
        #expect(state.transcript.map(\.id) == ["notice", "suggestions"])
        #expect(state.detail?.hasStory == false)
    }

    @Test("본문에 있는 허용 이미지만 뷰어로 열고 인물 이미지만 클릭 이벤트를 보낸다")
    func opensOnlyImagesInDetail() async throws {
        let character = "https://cdn.manyak.app/characters/originals/a.webp"
        let scene = "https://cdn.manyak.app/scenes/originals/s.webp"
        let store = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        let output = "[[\(character)]]\n\n서린: 안녕"
        details.calls.resolve(
            .success(
                chatDetail(
                    turns: [ChatTurn(id: 1, userInput: "입력", aiOutput: output, choices: [], reachedEnding: nil)],
                    prologue: "[[\(scene)]]\n\n프롤로그"
                )
            )
        )
        #expect(await waitUntil { store.state.content == .room })
        let outside = try #require(URL(string: "https://cdn.manyak.app/characters/originals/other.webp"))
        store.send(.openImage(outside, isCharacter: true))
        store.send(.openImage(try #require(URL(string: scene)), isCharacter: false))
        #expect(await waitUntil { store.state.imageViewerURL?.absoluteString == scene })
        store.send(.closeImageViewer)
        store.send(.openImage(try #require(URL(string: character)), isCharacter: true))
        #expect(await waitUntil { store.state.imageViewerURL?.absoluteString == character })
        #expect(analytics.names == ["client_chat_viewed", "client_chat_characterImage_clicked"])
    }
}
