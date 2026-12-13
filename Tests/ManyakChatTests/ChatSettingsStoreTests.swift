import Foundation
import ManyakTesting
import Testing

@testable import ManyakChat
@testable import ManyakCommon

@MainActor
@Suite("채팅 응답 설정, 기기 설정과 실시간 이미지 안내")
struct ChatSettingsStoreTests {
    private let analytics = AnalyticsLog()
    private let details = FakeChatDetails()
    private let streams = FakeStreams()
    private let clock = ManualClock()
    private let models = FakeChatModels(
        .success([
            ChatModel(code: "LITE", name: "라이트", turnCost: 20),
            ChatModel(code: "AURORA", name: "오로라", turnCost: 50),
        ])
    )

    private func opened(
        preferences: FakeChatPreferences = FakeChatPreferences()
    ) async -> (ChatRoomStore, CollectedEffects<ChatRoomEffect>) {
        let store = ChatRoomStore(
            chatId: "chat-1",
            details: details,
            models: models,
            streams: streams,
            choices: FakeChoices(),
            preferences: preferences,
            trials: nil,
            credits: StubMemberCredit(),
            menu: ChatMenuFakes().services,
            analytics: analytics,
            clock: clock
        )
        let effects = CollectedEffects(store.effects())
        store.send(.appeared)
        _ = await waitUntil { details.calls.waitingCount == 1 }
        details.calls.resolve(.success(chatDetail(turns: [turn(1)])))
        _ = await waitUntil { store.state.content == .room && store.state.selectedModel != nil }
        return (store, effects)
    }

    // MARK: 응답 설정

    @Test("이프 내역이 닫힘을 반영하기 전에는 모델 버튼, 설정 버튼, 메뉴 버튼이 다른 시트를 열지 않는다")
    func otherSheetsWaitForHistoryClose() async {
        let (store, _) = await opened()
        store.send(.menu(.openHistory))
        #expect(await waitUntil { store.state.menu.history != nil })

        // 바깥을 눌러 닫은 시트는 닫히는 애니메이션이 끝나야 닫힘을 보내고, 그 사이 막대 버튼이 탭을 받습니다.
        store.send(.settings(.openResponse))
        store.send(.settings(.openSettings))
        store.send(.menu(.open))
        store.send(.menu(.closeHistory))
        #expect(await waitUntil { store.state.menu.history == nil })
        #expect(store.state.settings.sheet == nil)
        #expect(!store.state.menu.isPresented)

        store.send(.settings(.openResponse))
        #expect(await waitUntil { store.state.settings.sheet == .response })
    }

    @Test("모델을 고르면 화면을 먼저 바꾸고 바꾼 필드만 저장하며 이미 고른 모델은 저장하지 않는다")
    func selectModel() async {
        let (store, _) = await opened()
        store.send(.settings(.selectModel(code: "LITE")))
        store.send(.settings(.selectModel(code: "AURORA")))
        #expect(await waitUntil { models.settingsCalls.waitingCount == 1 })
        await store.awaitDispatchedEvents()
        #expect(store.state.selectedModel?.code == "AURORA")
        #expect(models.changes == [.model(code: "AURORA")])
        _ = models.settingsCalls.resolve(.success(()))
        #expect(await waitUntil { store.state.settings.savedModel == "AURORA" })
        #expect(store.state.selectedModel?.code == "AURORA")
    }

    @Test("모델 저장에 실패하면 이전 모델로 되돌리고 알리되 그사이 다른 모델을 골랐으면 되돌리지 않는다")
    func modelSaveFailure() async {
        let (store, effects) = await opened()
        store.send(.settings(.selectModel(code: "AURORA")))
        #expect(await waitUntil { models.settingsCalls.waitingCount == 1 })
        _ = models.settingsCalls.resolve(.failure(.unknown))
        #expect(await waitUntil { effects.received == [.modelChangeFailed] })
        await store.awaitDispatchedEvents()
        #expect(store.state.selectedModel?.code == "LITE")

        // 저장 중에 다시 고르면 앞 요청을 끊지 않고 둘 다 보냅니다. 앞 요청의 늦은 실패는 방금 고른 값을 되돌리지 않습니다.
        store.send(.settings(.selectModel(code: "AURORA")))
        store.send(.settings(.selectModel(code: "LITE")))
        #expect(await waitUntil { models.settingsCalls.waitingCount == 2 })
        #expect(models.changes == [.model(code: "AURORA"), .model(code: "AURORA"), .model(code: "LITE")])
        _ = models.settingsCalls.resolve(.failure(.unknown))
        #expect(await waitUntil { models.settingsCalls.waitingCount == 1 })
        await store.awaitDispatchedEvents()
        #expect(store.state.selectedModel?.code == "LITE")
        // 마지막 선택이 실패하면 서버에 저장됐다고 아는 모델로 되돌립니다.
        _ = models.settingsCalls.resolve(.failure(.unknown))
        #expect(await waitUntil { effects.received == [.modelChangeFailed, .modelChangeFailed] })
        await store.awaitDispatchedEvents()
        #expect(store.state.selectedModel?.code == "LITE")
    }

    @Test("긴 응답은 시트를 연 채 저장하고 실패하면 되돌린다")
    func longResponse() async {
        let (store, effects) = await opened()
        store.send(.settings(.openResponse))
        store.send(.settings(.setLongResponse(true)))
        #expect(await waitUntil { models.settingsCalls.waitingCount == 1 })
        #expect(models.changes == [.longResponse(true)])
        await store.awaitDispatchedEvents()
        #expect(store.state.settings.longResponse && store.state.settings.sheet == .response)
        _ = models.settingsCalls.resolve(.failure(.unknown))
        #expect(await waitUntil { effects.received == [.longResponseChangeFailed] })
        await store.awaitDispatchedEvents()
        #expect(!store.state.settings.longResponse)
        #expect(store.state.settings.sheet == .response)
    }

    // MARK: 기기 설정

    @Test("기기 설정은 기기에 저장하고 실시간 이미지는 생성 중에 바꿔도 진행 중 요청은 시작 때 값을 유지한다")
    func deviceSettingsAndSnapshot() async {
        let preferences = FakeChatPreferences()
        let (store, _) = await opened(preferences: preferences)
        store.send(.settings(.openSettings))
        store.send(.settings(.setRealtimeImage(true)))
        store.send(.settings(.setChoices(false)))
        #expect(await waitUntil { preferences.realtimeImageEnabled && !preferences.choicesEnabled })
        await store.awaitDispatchedEvents()
        #expect(store.state.settings.sheet == .settings)
        #expect(analytics.names.contains("client_chat_choicesToggle_clicked"))

        guard let id = store.state.composer.blocks.last?.id else { return }
        store.send(.composer(.editBlock(id: id, text: "문을 연다")))
        store.send(.send)
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        store.send(.settings(.setRealtimeImage(false)))
        #expect(await waitUntil { !preferences.realtimeImageEnabled })
        await store.awaitDispatchedEvents()
        #expect(store.state.generation?.realtimeImage == true)
        guard case .continue(_, _, _, let realtimeImage) = streams.requests.first else {
            Issue.record("이어쓰기 요청이 없습니다")
            return
        }
        #expect(realtimeImage)
    }

    @Test("블럭 입력을 끄면 쓰던 입력을 일반 입력으로 옮기고 기기에 저장한다")
    func blockInputToggle() async {
        let preferences = FakeChatPreferences()
        let (store, _) = await opened(preferences: preferences)
        guard let id = store.state.composer.blocks.last?.id else { return }
        store.send(.composer(.editBlock(id: id, text: "안녕")))
        store.send(.settings(.setBlockInput(false)))
        #expect(await waitUntil { store.state.composer.mode == .plain })
        #expect(store.state.composer.plainText.contains("안녕"))
        #expect(preferences.inputMode == .plain)
        #expect(analytics.names.last == "client_chat_inputMode_selected")
    }

    // MARK: 실시간 이미지 안내

    /// 마지막 칸에 쓰고 보내 응답을 확정합니다.
    private func completeTurn(_ store: ChatRoomStore, turns: Int) async {
        guard let id = store.state.composer.blocks.last?.id else { return }
        store.send(.composer(.editBlock(id: id, text: "문을 연다")))
        _ = await waitUntil { store.state.composer.hasInput }
        store.send(.send)
        _ = await waitUntil { streams.calls.waitingCount == 1 }
        streams.calls.resolve(.success(.completed))
        _ = await waitUntil { details.calls.waitingCount == 1 }
        details.calls.resolve(.success(chatDetail(turns: (1...Int64(turns)).map { turn($0) })))
        _ = await waitUntil { !store.state.isGenerating && !store.isRunning(ChatRoomStore.Work.generation) }
    }

    @Test("기기 누적 두 번째 정상 이어쓰기에 이미지가 꺼져 있으면 500ms 뒤 설정 시트와 안내를 연다")
    func guideOnSecondCompletion() async {
        let preferences = FakeChatPreferences(completedTurns: 1)
        let (store, _) = await opened(preferences: preferences)
        await completeTurn(store, turns: 2)
        #expect(preferences.completedTurns == 2)
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        #expect(!store.state.settings.isImageGuidePresented)
        clock.advance(by: .milliseconds(500))
        #expect(await waitUntil { store.state.settings.isImageGuidePresented })
        #expect(store.state.settings.sheet == .settings)

        // 확인은 안내만 닫고 시트는 둡니다. 세 번째 완료에는 다시 열지 않습니다.
        store.send(.settings(.closeImageGuide))
        #expect(await waitUntil { !store.state.settings.isImageGuidePresented })
        #expect(store.state.settings.sheet == .settings)
    }

    @Test("강조한 스위치를 켜면 안내만 닫고 설정을 바꾼다")
    func guideSwitch() async {
        let preferences = FakeChatPreferences(completedTurns: 1)
        let (store, _) = await opened(preferences: preferences)
        await completeTurn(store, turns: 2)
        _ = await waitUntil { clock.pendingSleepCount == 1 }
        clock.advance(by: .milliseconds(500))
        #expect(await waitUntil { store.state.settings.isImageGuidePresented })
        store.send(.settings(.setRealtimeImage(true)))
        #expect(await waitUntil { !store.state.settings.isImageGuidePresented })
        #expect(store.state.realtimeImageEnabled && preferences.realtimeImageEnabled)
        #expect(store.state.settings.sheet == .settings)
        store.send(.settings(.close))
        #expect(await waitUntil { store.state.settings.sheet == nil })
    }

    @Test("이미지가 켜져 있거나 기록을 읽지 못하면 안내를 열지 않고 두 번째 순간이 지나면 다시 판정하지 않는다")
    func noGuide() async {
        let on = FakeChatPreferences(realtimeImageEnabled: true, completedTurns: 1)
        let (store, _) = await opened(preferences: on)
        await completeTurn(store, turns: 2)
        #expect(on.completedTurns == 2)
        #expect(clock.pendingSleepCount == 0)
        store.send(.settings(.setRealtimeImage(false)))
        await completeTurn(store, turns: 3)
        #expect(on.completedTurns == 3)
        #expect(clock.pendingSleepCount == 0)
        #expect(!store.state.settings.isImageGuidePresented)
    }

    @Test("기록을 저장하지 못하면 안내를 열지 않는다")
    func recordFailure() async {
        let (store, _) = await opened(preferences: FakeChatPreferences(completedTurns: nil))
        await completeTurn(store, turns: 2)
        #expect(clock.pendingSleepCount == 0)
        #expect(store.state.settings.sheet == nil)
    }

    @Test("기다리는 동안 다음 전송이 시작되면 미루고 그 생성이 끝난 뒤 다시 500ms를 잰다")
    func guideWaitsForNextGeneration() async {
        let preferences = FakeChatPreferences(completedTurns: 1)
        let (store, _) = await opened(preferences: preferences)
        await completeTurn(store, turns: 2)
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        guard let id = store.state.composer.blocks.last?.id else { return }
        store.send(.composer(.editBlock(id: id, text: "다음")))
        _ = await waitUntil { store.state.composer.hasInput }
        store.send(.send)
        #expect(await waitUntil { streams.calls.waitingCount == 1 && clock.pendingSleepCount == 0 })
        clock.advance(by: .milliseconds(500))
        #expect(!store.state.settings.isImageGuidePresented)
        streams.calls.resolve(.success(.completed))
        _ = await waitUntil { details.calls.waitingCount == 1 }
        details.calls.resolve(.success(chatDetail(turns: [turn(1), turn(2), turn(3)])))
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        clock.advance(by: .milliseconds(500))
        #expect(await waitUntil { store.state.settings.isImageGuidePresented })
    }

    @Test("채팅 응답 시트가 열려 있으면 안내를 겹쳐 열지 않고 다음 생성 뒤로 미룬다")
    func guideDeferredBehindResponseSheet() async {
        let (store, _) = await opened(preferences: FakeChatPreferences(completedTurns: 1))
        store.send(.settings(.openResponse))
        await completeTurn(store, turns: 2)
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        clock.advance(by: .milliseconds(500))
        #expect(await waitUntil { !store.isRunning(ChatRoomStore.Work.imageGuide) })
        #expect(store.state.settings.sheet == .response && !store.state.settings.isImageGuidePresented)
        store.send(.settings(.close))
        await completeTurn(store, turns: 3)
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        clock.advance(by: .milliseconds(500))
        #expect(await waitUntil { store.state.settings.isImageGuidePresented })
    }
}
