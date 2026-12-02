import Foundation
import ManyakTesting
import Testing

@testable import ManyakChat
@testable import ManyakCommon

@MainActor
@Suite("채팅방 생성과 추천")
struct ChatGenerationStoreTests {
    private let analytics = AnalyticsLog()
    private let details = FakeChatDetails()
    private let streams = FakeStreams()
    private let choices = FakeChoices()
    private let clock = ManualClock()

    private func makeStore(choicesEnabled: Bool = true, realtimeImage: Bool = false) -> ChatRoomStore {
        ChatRoomStore(
            chatId: "chat-1",
            details: details,
            models: FakeChatModels(),
            streams: streams,
            choices: choices,
            preferences: FakeChatPreferences(choicesEnabled: choicesEnabled, realtimeImageEnabled: realtimeImage),
            trials: nil,
            credits: StubMemberCredit(),
            menu: ChatMenuFakes().services,
            analytics: analytics,
            clock: clock
        )
    }

    /// 마지막 턴에 추천이 있는 방을 엽니다. 추천 생성은 일어나지 않습니다.
    private func opened(
        _ detail: ChatDetail = chatDetail(turns: [turn(1)]),
        choicesEnabled: Bool = true,
        realtimeImage: Bool = false
    ) async -> (ChatRoomStore, CollectedEffects<ChatRoomEffect>) {
        let store = makeStore(choicesEnabled: choicesEnabled, realtimeImage: realtimeImage)
        let effects = CollectedEffects(store.effects())
        store.send(.appeared)
        _ = await waitUntil { details.calls.waitingCount == 1 }
        details.calls.resolve(.success(detail))
        _ = await waitUntil { store.state.content == .room }
        return (store, effects)
    }

    /// 마지막 칸(대사)에 씁니다. 칸 ID는 비우거나 채울 때 새로 매기므로 지금 칸에서 읽습니다.
    private func type(_ store: ChatRoomStore, _ text: String) async {
        guard let id = store.state.composer.blocks.last?.id else { return }
        store.send(.composer(.editBlock(id: id, text: text)))
        _ = await waitUntil { store.state.composer.hasInput }
    }

    @Test("보내면 입력을 비우고 진행 블록에 조각을 도착 순서대로 쌓은 뒤 상세를 받은 순간 확정 턴으로 바꾼다")
    func continueAndConfirm() async {
        let (store, effects) = await opened(realtimeImage: true)
        await type(store, "문을 연다")
        store.send(.send)
        #expect(await waitUntil { streams.calls.waitingCount == 1 && store.state.isGenerating })
        #expect(
            streams.requests == [
                .continue(userInput: "문을 연다", source: .typed, lastTurnId: 1, realtimeImage: true)
            ]
        )
        #expect(!store.state.composer.hasInput)
        // 보낸 순간 한 번 햅틱을 줍니다.
        #expect(store.state.sentCount == 1)
        #expect(store.state.generation?.userInput == "문을 연다")
        await streams.emit(.started(generationId: "g"))
        await streams.emit(.token("검"))
        await streams.emit(.characterImage(name: "서린", url: "https://cdn.manyak.app/characters/originals/a.webp"))
        await streams.emit(.characterImage(name: "서린", url: "https://evil.example.com/a.webp"))
        await streams.emit(.token("사"))
        await streams.emit(.token("장"))
        #expect(
            await waitUntil {
                store.state.generation?.pieces == [
                    .text("검"), .image(name: "서린", url: "https://cdn.manyak.app/characters/originals/a.webp"),
                    .text("사장"),
                ]
            }
        )
        streams.calls.resolve(.success(.completed))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        // 상세를 받기 전에는 진행 블록을 지우지 않습니다.
        #expect(store.state.isGenerating)
        details.calls.resolve(.success(chatDetail(turns: [turn(1), turn(2)])))
        #expect(await waitUntil { !store.state.isGenerating && store.state.detail?.turns.count == 2 })
        #expect(effects.received.isEmpty)
        #expect(analytics.names.contains("client_chat_messageInput_submitted"))
    }

    @Test("명시적 실패는 상세를 보이고 보낸 입력을 되살리며 실패를 알린다")
    func failedRestoresInput() async {
        let (store, effects) = await opened()
        await type(store, "문을 연다")
        store.send(.send)
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        streams.calls.resolve(.success(.failed))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1)])))
        #expect(await waitUntil { effects.received == [.streamFailed] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(!store.state.isGenerating)
        #expect(store.state.composer.userInput == "문을 연다")
        #expect(analytics.names.last == "client_chat_streamError_shown")
    }

    @Test("409 거절은 입력을 되살리고 알리지 않으며 그 밖의 거절은 알린다")
    func rejectedConflictIsSilent() async {
        let (store, effects) = await opened()
        await type(store, "문을 연다")
        store.send(.send)
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        streams.calls.resolve(.success(.rejected(status: 409, error: .server(status: 409, code: nil, requestId: nil))))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1)])))
        #expect(await waitUntil { !store.state.isGenerating && store.state.composer.userInput == "문을 연다" })
        #expect(await waitUntil { !store.isRunning(ChatRoomStore.Work.generation) })
        store.send(.send)
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        streams.calls.resolve(.success(.rejected(status: 503, error: .server(status: 503, code: nil, requestId: nil))))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1)])))
        #expect(await waitUntil { effects.received == [.streamFailed] })
    }

    @Test("402는 상세를 읽지 않고 입력을 되살려 이프 부족 시트를 연다")
    func shortage() async {
        let (store, effects) = await opened()
        await type(store, "문을 연다")
        store.send(.send)
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        streams.calls.resolve(.success(.rejected(status: 402, error: .server(status: 402, code: nil, requestId: nil))))
        #expect(await waitUntil { store.state.shortage.isPresented })
        #expect(effects.received.isEmpty)
        #expect(store.state.composer.userInput == "문을 연다")
        #expect(details.calls.callCount == 1)
    }

    @Test("결과를 모르면 확정 턴이 늘었을 때 완료로, 늘지 않았으면 입력을 되살리고 실패를 알린다")
    func unknownResult() async {
        let (store, effects) = await opened()
        await type(store, "첫째")
        store.send(.send)
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        streams.calls.resolve(.success(.unreachable))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1), turn(2)])))
        #expect(await waitUntil { !store.state.isGenerating && store.state.detail?.turns.count == 2 })
        #expect(!store.state.composer.hasInput)
        #expect(await waitUntil { !store.isRunning(ChatRoomStore.Work.generation) })
        await type(store, "둘째")
        store.send(.send)
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        streams.calls.resolve(.success(.dropped))
        // 생성 ID 없이 끊겼으니 상세로 진행 중 생성을 찾고, 없으면 결과를 상세로 판정합니다.
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1), turn(2)])))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1), turn(2)])))
        #expect(await waitUntil { effects.received == [.streamFailed] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.composer.userInput == "둘째")
    }

    @Test("확정용 상세를 즉시와 1, 2, 4초 뒤에도 못 읽으면 완료는 방 오류 상태가 된다")
    func confirmationDetailRetries() async {
        let (store, _) = await opened()
        await type(store, "문을 연다")
        store.send(.send)
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        streams.calls.resolve(.success(.completed))
        for seconds in [0, 1, 2, 4] {
            if seconds > 0 {
                #expect(await waitUntil { clock.pendingSleepCount == 1 })
                clock.advance(by: .seconds(seconds))
            }
            #expect(await waitUntil { details.calls.waitingCount == 1 })
            details.calls.resolve(.failure(.network))
        }
        #expect(await waitUntil { store.state.content == .failed && !store.state.isGenerating })
        #expect(details.calls.callCount == 5)
    }

    @Test("확정 뒤 마지막 턴에 추천이 없으면 만들고 다시 읽은 상세의 추천을 보인다")
    func generatesChoicesAfterConfirm() async {
        let (store, _) = await opened()
        await type(store, "문을 연다")
        store.send(.send)
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        streams.calls.resolve(.success(.completed))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        let bare = ChatTurn(id: 2, userInput: "문을 연다", aiOutput: "응답", choices: [], reachedEnding: nil)
        details.calls.resolve(.success(chatDetail(turns: [turn(1), bare])))
        #expect(
            await waitUntil {
                choices.calls.waitingCount == 1 && store.state.visibleChoicesProgress == .loading(turnId: 2)
            }
        )
        choices.calls.resolve(.success(()))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        let chosen = ChatTurn(id: 2, userInput: "문을 연다", aiOutput: "응답", choices: ["가", "나", "다"], reachedEnding: nil)
        details.calls.resolve(.success(chatDetail(turns: [turn(1), chosen])))
        #expect(await waitUntil { store.state.suggestions.items == ["가", "나", "다"] })
        #expect(store.state.visibleChoicesProgress == nil)
    }

    @Test("추천을 만들지 못하면 다시 시도를 보이고 추천이 꺼져 있으면 만들지 않는다")
    func choicesFailureAndToggle() async {
        let bare = ChatTurn(id: 1, userInput: "입력", aiOutput: "응답", choices: [], reachedEnding: nil)
        let (store, _) = await opened(chatDetail(turns: [bare]))
        #expect(await waitUntil { choices.calls.waitingCount == 1 })
        choices.calls.resolve(.failure(.network))
        #expect(await waitUntil { store.state.visibleChoicesProgress == .failed(turnId: 1) })
        store.send(.suggestion(.retry))
        #expect(await waitUntil { choices.calls.waitingCount == 1 })
        let off = makeStore(choicesEnabled: false)
        off.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [bare])))
        #expect(await waitUntil { off.state.content == .room && !off.hasRunningTasks })
        #expect(choices.calls.callCount == 2)
    }

    @Test("입력이 비면 보이는 추천 가운데 하나를 블럭 모양으로 맞춰 바로 보낸다")
    func randomSend() async throws {
        let detail = chatDetail(turns: [
            ChatTurn(id: 4, userInput: "입력", aiOutput: "응답", choices: ["  ", "*주변을 살핀다* 누구?"], reachedEnding: nil)
        ])
        let (store, _) = await opened(detail)
        #expect(store.state.randomSendAvailability == true)
        store.send(.send)
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        #expect(
            streams.requests == [
                .continue(
                    userInput: "*주변을 살핀다*\n\n누구?",
                    source: .choice(sourceTurnId: 4, order: 2),
                    lastTurnId: 4,
                    realtimeImage: false
                )
            ]
        )
        #expect(analytics.names.contains("client_chat_choiceOption_selected"))
        let submitted = try #require(analytics.names.last)
        #expect(submitted == "client_chat_messageInput_submitted")
    }

    @Test("채운 추천을 그대로 보내면 추천, 고쳐 보내면 고친 추천이고 쓰던 입력이 있으면 바꿀지 묻는다")
    func fillSources() async {
        let detail = chatDetail(turns: [
            ChatTurn(id: 4, userInput: "입력", aiOutput: "응답", choices: ["문을 연다"], reachedEnding: nil)
        ])
        let (store, _) = await opened(detail)
        await type(store, "쓰던 입력")
        store.send(.suggestion(.fill(position: 0)))
        #expect(await waitUntil { store.state.pendingFill == 0 })
        store.send(.suggestion(.cancelFill))
        store.send(.suggestion(.confirmFill(position: 0)))
        #expect(await waitUntil { store.state.composer.userInput == "문을 연다" && store.state.pendingFill == nil })
        store.send(.send)
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        #expect(
            streams.requests.last
                == .continue(
                    userInput: "문을 연다",
                    source: .choice(sourceTurnId: 4, order: 1),
                    lastTurnId: 4,
                    realtimeImage: false
                )
        )
        streams.calls.resolve(.success(.failed))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(detail))
        #expect(await waitUntil { !store.state.isGenerating && !store.isRunning(ChatRoomStore.Work.generation) })
        let revision = store.state.composer.revision
        store.send(.suggestion(.fill(position: 0)))
        store.send(.suggestion(.confirmFill(position: 0)))
        #expect(await waitUntil { store.state.composer.revision > revision && store.state.pendingFill == nil })
        let id = store.state.composer.blocks.first { $0.text == "문을 연다" }?.id ?? 0
        store.send(.composer(.editBlock(id: id, text: "문을 박차고 연다")))
        #expect(await waitUntil { store.state.composer.userInput == "문을 박차고 연다" })
        store.send(.send)
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        #expect(
            streams.requests.last
                == .continue(
                    userInput: "문을 박차고 연다",
                    source: .editedChoice(sourceTurnId: 4, order: 1),
                    lastTurnId: 4,
                    realtimeImage: false
                )
        )
    }

    @Test("추천 채우기는 실제로 채울 때 한 번만 세고 바꿀지 묻다 취소하면 세지 않는다")
    func fillCountedOnce() async {
        let detail = chatDetail(turns: [
            ChatTurn(id: 4, userInput: "입력", aiOutput: "응답", choices: ["문을 연다"], reachedEnding: nil)
        ])
        let (store, _) = await opened(detail)
        let fillEvent = "client_chat_choiceFillButton_clicked"
        store.send(.suggestion(.fill(position: 0)))
        #expect(await waitUntil { store.state.composer.userInput == "문을 연다" })
        #expect(analytics.names.filter { $0 == fillEvent }.count == 1)
        store.send(.suggestion(.fill(position: 0)))
        #expect(await waitUntil { store.state.pendingFill == 0 })
        store.send(.suggestion(.cancelFill))
        #expect(await waitUntil { store.state.pendingFill == nil })
        #expect(analytics.names.filter { $0 == fillEvent }.count == 1)
        store.send(.suggestion(.fill(position: 0)))
        #expect(await waitUntil { store.state.pendingFill == 0 })
        store.send(.suggestion(.confirmFill(position: 0)))
        #expect(await waitUntil { store.state.pendingFill == nil })
        #expect(analytics.names.filter { $0 == fillEvent }.count == 2)
    }

    @Test("채운 추천을 보냈다가 실패해 되살리면 다시 보내도 추천 출처를 싣는다")
    func restoredFillKeepsSource() async {
        let detail = chatDetail(turns: [
            ChatTurn(id: 4, userInput: "입력", aiOutput: "응답", choices: ["문을 연다"], reachedEnding: nil)
        ])
        let (store, _) = await opened(detail)
        store.send(.suggestion(.fill(position: 0)))
        #expect(await waitUntil { store.state.composer.userInput == "문을 연다" })
        store.send(.send)
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        streams.calls.resolve(.success(.rejected(status: 503, error: .server(status: 503, code: nil, requestId: nil))))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(detail))
        #expect(await waitUntil { !store.state.isGenerating && !store.isRunning(ChatRoomStore.Work.generation) })
        store.send(.send)
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        #expect(
            streams.requests.last
                == .continue(
                    userInput: "문을 연다",
                    source: .choice(sourceTurnId: 4, order: 1),
                    lastTurnId: 4,
                    realtimeImage: false
                )
        )
    }

    @Test("결과를 확인하는 동안 방을 떠나면 재조회를 멈추고 실패를 알리거나 기록하지 않는다")
    func leavingDuringSettle() async {
        var store: ChatRoomStore? = makeStore()
        store?.send(.appeared)
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1)])))
        #expect(await waitUntil { store?.state.content == .room })
        if let id = store?.state.composer.blocks.last?.id { store?.send(.composer(.editBlock(id: id, text: "문"))) }
        #expect(await waitUntil { store?.state.composer.hasInput == true })
        store?.send(.send)
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        streams.calls.resolve(.success(.failed))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        store = nil
        #expect(await waitUntil { details.calls.waitingCount == 0 })
        #expect(!analytics.names.contains("client_chat_streamError_shown"))
    }
}
