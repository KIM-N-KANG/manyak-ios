import Foundation
import ManyakTesting
import Observation
import Testing

@testable import ManyakChat
@testable import ManyakCommon

@MainActor
@Suite("채팅방 재생성과 엔딩 턴")
struct ChatRegenerateStoreTests {
    private let analytics = AnalyticsLog()
    private let details = FakeChatDetails()
    private let streams = FakeStreams()
    private let clock = ManualClock()
    private let menu = ChatMenuFakes()

    private func makeStore(
        models: [ChatModel] = [],
        credits: FakeMemberCredit? = nil,
        policy: CreditPolicy? = nil,
        trials: Trials? = nil,
        realtimeImage: Bool = false
    ) -> ChatRoomStore {
        ChatRoomStore(
            chatId: "chat-1",
            details: details,
            models: FakeChatModels(.success(models)),
            streams: streams,
            choices: FakeChoices(),
            preferences: FakeChatPreferences(realtimeImageEnabled: realtimeImage),
            trials: trials.map { StubTrials($0) },
            credits: credits ?? StubMemberCredit(),
            policies: policy.map { StubCreditPolicy($0) },
            menu: menu.services,
            analytics: analytics,
            clock: clock
        )
    }

    private func opened(
        _ detail: ChatDetail = chatDetail(turns: [turn(1), turn(2)]),
        store: ChatRoomStore? = nil
    ) async -> (ChatRoomStore, CollectedEffects<ChatRoomEffect>) {
        let store = store ?? makeStore()
        let effects = CollectedEffects(store.effects())
        store.send(.appeared)
        _ = await waitUntil { details.calls.waitingCount == 1 }
        details.calls.resolve(.success(detail))
        _ = await waitUntil { store.state.content == .room && !store.isRunning(ChatRoomStore.Work.models) }
        return (store, effects)
    }

    /// 마지막 턴의 다시 생성을 누르고 확인합니다.
    private func confirmRegenerate(_ store: ChatRoomStore, turnId: Int64 = 2) async {
        store.send(.turn(.regenerate(turnId: turnId)))
        #expect(await waitUntil { store.state.pendingTurnConfirmation == .regenerate(turnId: turnId) })
        store.send(.turn(.confirm(.regenerate(turnId: turnId))))
        #expect(await waitUntil { streams.calls.waitingCount == 1 && store.state.isGenerating })
    }

    private func regenerated(_ id: Int64, output: String) -> ChatTurn {
        ChatTurn(id: id, userInput: "입력 \(id)", aiOutput: output, choices: ["새 선택"], reachedEnding: nil)
    }

    // MARK: 버튼 자리

    @Test("다시 생성은 마지막 턴에만 있고 엔딩에 닿았거나 응답이 비면 없다. 엔딩 뒤 턴에는 다시 있다")
    func regenerableTurn() {
        var state = ChatRoomState()
        state.detail = chatDetail(turns: [turn(1), turn(2)])
        #expect(state.regenerableTurnId == 2)
        state.detail = chatDetail(turns: [turn(1), turn(2, ending: "진실")])
        #expect(state.regenerableTurnId == nil)
        state.detail = chatDetail(turns: [turn(1, ending: "진실"), turn(2)])
        #expect(state.regenerableTurnId == 2)
        state.detail = chatDetail(turns: [
            ChatTurn(id: 1, userInput: "입력", aiOutput: " ", choices: [], reachedEnding: nil)
        ])
        #expect(state.regenerableTurnId == nil)
        state.detail = chatDetail(turns: [])
        #expect(state.regenerableTurnId == nil)
    }

    // MARK: 확인 창

    @Test("누르면 클릭을 세고 확인 창만 연다. 취소하면 요청하지 않는다")
    func confirmationBeforeRequest() async {
        let (store, _) = await opened()
        store.send(.turn(.regenerate(turnId: 2)))
        #expect(await waitUntil { store.state.pendingTurnConfirmation == .regenerate(turnId: 2) })
        #expect(analytics.names.last == "client_chat_regenerateButton_clicked")
        store.send(.turn(.cancelConfirmation))
        #expect(await waitUntil { store.state.pendingTurnConfirmation == nil })
        #expect(streams.requests.isEmpty)
        #expect(!store.state.isGenerating)
    }

    @Test("엔딩 도달 턴, 마지막이 아닌 턴과 생성 중에는 확인 창을 열지 않는다")
    func ignoredTaps() async {
        let (ended, endedEffects) = await opened(chatDetail(turns: [turn(1), turn(2, ending: "진실")]))
        ended.send(.turn(.regenerate(turnId: 2)))
        ended.send(.turn(.regenerate(turnId: 1)))
        // Intent는 차례로 처리하므로 뒤에 보낸 안내가 오면 앞의 탭 처리도 끝났습니다.
        ended.send(.composer(.lockedInputTapped))
        #expect(await waitUntil { endedEffects.received == [.inputLocked] })
        #expect(ended.state.pendingTurnConfirmation == nil)
        #expect(!analytics.names.contains("client_chat_regenerateButton_clicked"))

        let (store, effects) = await opened()
        await confirmRegenerate(store)
        store.send(.turn(.regenerate(turnId: 2)))
        store.send(.composer(.lockedInputTapped))
        #expect(await waitUntil { effects.received == [.inputLocked] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.pendingTurnConfirmation == nil)
        #expect(streams.requests.count == 1)
    }

    @Test("이미 닫힌 창의 확정은 다시 보내지 않는다")
    func duplicateConfirm() async {
        let (store, effects) = await opened()
        await confirmRegenerate(store)
        store.send(.turn(.confirm(.regenerate(turnId: 2))))
        store.send(.composer(.lockedInputTapped))
        #expect(await waitUntil { effects.received == [.inputLocked] })
        #expect(streams.requests.count == 1)
    }

    @Test("알림창이 닫히며 보낸 취소가 확정보다 먼저 와도 재생성을 시작한다")
    func cancelBeforeConfirm() async {
        let (store, _) = await opened()
        store.send(.turn(.regenerate(turnId: 2)))
        #expect(await waitUntil { store.state.pendingTurnConfirmation == .regenerate(turnId: 2) })
        store.send(.turn(.cancelConfirmation))
        store.send(.turn(.confirm(.regenerate(turnId: 2))))
        #expect(await waitUntil { streams.calls.waitingCount == 1 && store.state.isGenerating })
        #expect(store.state.pendingTurnConfirmation == nil)
    }

    // MARK: 진행과 결과

    @Test("확정하면 마지막 턴 응답 자리에 진행 블록을 두고 쓰던 입력은 그대로 둔 채 새 응답으로 바꾼다")
    func regenerateAndConfirm() async {
        let (store, effects) = await opened(store: makeStore(realtimeImage: true))
        store.send(.composer(.editBlock(id: store.state.composer.blocks.last?.id ?? 0, text: "쓰던 입력")))
        #expect(await waitUntil { store.state.composer.hasInput })
        await confirmRegenerate(store)
        #expect(streams.requests == [.regenerate(turnId: 2, realtimeImage: true)])
        #expect(store.state.generation?.kind == .regenerate(turnId: 2))
        #expect(store.state.composer.userInput == "쓰던 입력")
        #expect(store.state.sentCount == 0)
        // 사용자 입력은 그대로 두고 응답과 추천을 진행 블록으로 바꿉니다.
        let items = store.state.transcript
        #expect(items.contains { if case .regenerating(let turn, _) = $0 { turn.id == 2 } else { false } })
        #expect(!items.contains { if case .suggestions = $0 { true } else { false } })
        await streams.emit(.started(generationId: "g"))
        await streams.emit(.token("새"))
        #expect(await waitUntil { store.state.generation?.pieces == [.text("새")] })
        streams.calls.resolve(.success(.completed))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1), regenerated(2, output: "새 응답")])))
        #expect(await waitUntil { !store.state.isGenerating })
        #expect(store.state.detail?.turns.last?.aiOutput == "새 응답")
        #expect(store.state.composer.userInput == "쓰던 입력")
        #expect(effects.received.isEmpty)
    }

    @Test("명시적 실패는 이전 응답을 그대로 보이고 실패를 알린다")
    func explicitFailureRestoresPrevious() async {
        let (store, effects) = await opened()
        await confirmRegenerate(store)
        await streams.emit(.token("새로 쓰던"))
        streams.calls.resolve(.success(.failed))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1), turn(2)])))
        #expect(await waitUntil { effects.received == [.streamFailed] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(!store.state.isGenerating)
        #expect(store.state.detail?.turns.last == turn(2))
        #expect(store.state.transcript.contains(.turn(turn(2))))
    }

    @Test("결과를 모르면 임의로 되돌리지 않고 상세의 확정 본문을 알리지 않고 보인다")
    func unknownShowsConfirmed() async {
        let (store, effects) = await opened()
        await confirmRegenerate(store)
        streams.calls.resolve(.success(.unreachable))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1), regenerated(2, output: "서버가 저장한 응답")])))
        #expect(await waitUntil { !store.state.isGenerating })
        #expect(store.state.detail?.turns.last?.aiOutput == "서버가 저장한 응답")
        #expect(effects.received.isEmpty)
    }

    @Test("생성 ID 없이 끊긴 EOF는 상세로 진행 중 생성을 찾고 없으면 확정 본문을 보인다")
    func droppedWithoutId() async {
        let (store, effects) = await opened()
        await confirmRegenerate(store)
        streams.calls.resolve(.success(.dropped))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1), turn(2)])))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1), turn(2)])))
        #expect(await waitUntil { !store.state.isGenerating })
        #expect(store.state.detail?.turns.last == turn(2))
        #expect(effects.received.isEmpty)
    }

    @Test("409 CHAT_ENDED는 알리지 않고 최신 상세를 보인다")
    func endedConflict() async {
        let (store, effects) = await opened()
        await confirmRegenerate(store)
        streams.calls.resolve(.success(.rejected(status: 409, error: .server(status: 409, code: nil, requestId: nil))))
        #expect(await waitUntil { details.calls.waitingCount == 1 })
        details.calls.resolve(.success(chatDetail(turns: [turn(1), turn(2, ending: "진실")])))
        #expect(await waitUntil { !store.state.isGenerating })
        #expect(store.state.detail?.turns.last?.reachedEnding == "진실")
        #expect(store.state.regenerableTurnId == nil)
        #expect(effects.received.isEmpty)
    }

    @Test("402는 상세를 읽지 않고 기존 응답을 둔 채 이프 부족 시트를 연다")
    func serverShortage() async {
        let (store, effects) = await opened()
        await confirmRegenerate(store)
        streams.calls.resolve(.success(.rejected(status: 402, error: .server(status: 402, code: nil, requestId: nil))))
        #expect(await waitUntil { store.state.shortage.isPresented })
        #expect(effects.received.isEmpty)
        #expect(!store.state.isGenerating)
        #expect(store.state.detail?.turns.last == turn(2))
        #expect(details.calls.callCount == 1)
    }

    // MARK: 아는 잔액

    @Test("아는 잔액이 비용에 모자라면 확인 없이 이프 부족 시트를 연다")
    func knownShortage() async {
        let store = makeStore(
            models: [ChatModel(code: "LITE", name: "라이트", turnCost: 10)],
            credits: FakeMemberCredit(MemberCredit(balance: 9, attendedToday: true)),
            policy: .chatSample,
            trials: .exhausted
        )
        let (opened, effects) = await opened(store: store)
        #expect(opened.state.selectedModel != nil)
        opened.send(.turn(.regenerate(turnId: 2)))
        #expect(await waitUntil { opened.state.shortage.isPresented })
        #expect(effects.received.isEmpty)
        #expect(opened.state.pendingTurnConfirmation == nil)
        #expect(
            analytics.names.suffix(2) == ["client_chat_regenerateButton_clicked", "client_creditShortageDialog_shown"]
        )
        #expect(streams.requests.isEmpty)
    }

    @Test("잔액이 넉넉하거나 체험이 남았거나 잔액을 모르면 확인 창을 연다")
    func notShort() async {
        let lite = ChatModel(code: "LITE", name: "라이트", turnCost: 10)
        let cases: [ChatRoomStore] = [
            makeStore(
                models: [lite],
                credits: FakeMemberCredit(MemberCredit(balance: 10, attendedToday: true)),
                policy: .chatSample,
                trials: .exhausted
            ),
            makeStore(
                models: [lite],
                credits: FakeMemberCredit(MemberCredit(balance: 0, attendedToday: true)),
                policy: .chatSample,
                trials: .remaining
            ),
            makeStore(models: [lite], credits: FakeMemberCredit(), policy: .chatSample, trials: .exhausted),
        ]
        for store in cases {
            let (opened, effects) = await opened(store: store)
            opened.send(.turn(.regenerate(turnId: 2)))
            #expect(await waitUntil { opened.state.pendingTurnConfirmation == .regenerate(turnId: 2) })
            #expect(effects.received.isEmpty)
        }
    }

    @Test("아는 잔액이 모자라면 보내지 않고 입력을 둔 채 이프 부족 시트를 열며 전송으로 세지 않는다")
    func knownShortageOnSend() async {
        let store = makeStore(
            models: [ChatModel(code: "LITE", name: "라이트", turnCost: 10)],
            credits: FakeMemberCredit(MemberCredit(balance: 9, attendedToday: true)),
            policy: .chatSample,
            trials: .exhausted
        )
        let (opened, effects) = await opened(store: store)
        opened.send(.composer(.editBlock(id: opened.state.composer.blocks.last?.id ?? 0, text: "문을 연다")))
        _ = await waitUntil { opened.state.composer.hasInput }
        opened.send(.send)
        #expect(await waitUntil { opened.state.shortage.isPresented })
        #expect(effects.received.isEmpty)
        #expect(opened.state.composer.userInput == "문을 연다")
        #expect(!analytics.names.contains("client_chat_messageInput_submitted"))
        #expect(streams.requests.isEmpty)
    }
}

@MainActor
@Observable
private final class StubCreditPolicy: CreditPolicyAccess {
    var policy: CreditPolicy?

    init(_ policy: CreditPolicy) {
        self.policy = policy
    }
}

@MainActor
@Observable
private final class StubTrials: TrialsAccess {
    var trials: Trials?

    init(_ trials: Trials) {
        self.trials = trials
    }

    func refresh() async throws(CancellationError) {}
}
