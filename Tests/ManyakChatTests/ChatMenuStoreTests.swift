import Foundation
import ManyakTesting
import Testing

@testable import ManyakChat
@testable import ManyakCommon

@MainActor
@Suite("채팅 메뉴와 이프 부족")
struct ChatMenuStoreTests {
    private let analytics = AnalyticsLog()
    private let details = FakeChatDetails()
    private let streams = FakeStreams()
    private let credits = StubMemberCredit(MemberCredit(balance: 1200, attendedToday: false))

    private func opened(
        _ detail: ChatDetail = chatDetail(turns: [turn(1), turn(2)]),
        menu: ChatMenuFakes
    ) async -> (ChatRoomStore, CollectedEffects<ChatRoomEffect>) {
        let store = ChatRoomStore(
            chatId: "chat-1",
            details: details,
            models: FakeChatModels(),
            streams: streams,
            choices: FakeChoices(),
            preferences: FakeChatPreferences(choicesEnabled: false),
            trials: nil,
            credits: credits,
            menu: menu.services,
            analytics: analytics,
            clock: ManualClock()
        )
        let effects = CollectedEffects(store.effects())
        store.send(.appeared)
        _ = await waitUntil { details.calls.waitingCount == 1 }
        details.calls.resolve(.success(detail))
        _ = await waitUntil { store.state.content == .room }
        return (store, effects)
    }

    // MARK: 이프 부족

    @Test("서버 402는 이프 부족 시트를 열고 충전은 시트를 닫으며 충전 화면으로 보낸다")
    func shortageCharge() async {
        let menu = ChatMenuFakes()
        let (store, effects) = await opened(menu: menu)
        let id = store.state.composer.blocks.last?.id ?? 0
        store.send(.composer(.editBlock(id: id, text: "문을 연다")))
        store.send(.send)
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        streams.calls.resolve(.success(.rejected(status: 402, error: .server(status: 402, code: nil, requestId: nil))))
        #expect(await waitUntil { store.state.shortage.sheet?.showsAttendance == true })
        #expect(analytics.names.contains("client_creditShortageDialog_shown"))
        #expect(store.state.composer.userInput == "문을 연다")

        store.send(.shortage(.charge))
        #expect(await waitUntil { effects.received == [.openCreditCharge] && !store.state.shortage.isPresented })
        #expect(analytics.names.last == "client_creditShortageDialog_chargeButton_clicked")
        // 되살린 입력은 충전에서 돌아와 다시 보낼 수 있게 남깁니다.
        #expect(store.state.composer.userInput == "문을 연다")
    }

    @Test("시트의 출석은 보상을 알리고 시트를 닫는다")
    func shortageAttendance() async {
        let menu = ChatMenuFakes()
        let (store, effects) = await opened(menu: menu)
        store.send(.shortage(.open))
        #expect(await waitUntil { store.state.shortage.sheet?.showsAttendance == true })
        store.send(.shortage(.claimAttendance))
        #expect(await waitUntil { menu.attendance.calls.waitingCount == 1 })
        await store.awaitDispatchedEvents()
        #expect(store.state.shortage.sheet?.phase == .claimingAttendance)
        menu.attendance.calls.resolve(.success(.rewarded(amount: 100)))
        #expect(await waitUntil { effects.received == [.attendance(.rewarded(amount: 100))] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(!store.state.shortage.isPresented)
    }

    // MARK: 메뉴 시트

    @Test("메뉴 시트는 열고 닫으며, 열린 동안에는 다른 시트가 떠 있는 것으로 본다")
    func menuSheet() async {
        let menu = ChatMenuFakes()
        let (store, _) = await opened(menu: menu)
        store.send(.menu(.open))
        #expect(await waitUntil { store.state.menu.isPresented })
        // 실시간 이미지 안내는 이 값을 보고 메뉴 시트 위에 겹쳐 뜨지 않습니다.
        #expect(store.state.hasOtherPresentation)

        // 메뉴 시트가 열린 동안 설정 버튼을 눌러도 설정 시트를 겹쳐 열지 않습니다. Intent는 차례대로 처리합니다.
        store.send(.settings(.openSettings))
        store.send(.menu(.close))
        #expect(await waitUntil { !store.state.menu.isPresented })
        #expect(store.state.settings.sheet == nil)
        #expect(!store.state.hasOtherPresentation)

        // 설정 시트가 열린 동안에는 메뉴 시트를 열지 않습니다.
        store.send(.settings(.openSettings))
        store.send(.menu(.open))
        store.send(.menu(.openHistory))
        #expect(await waitUntil { store.state.menu.history != nil })
        #expect(store.state.settings.sheet == .settings)
        #expect(!store.state.menu.isPresented)
    }

    @Test("삭제 중에는 메뉴 시트를 열지 않는다")
    func menuSheetWhileDeleting() async {
        let menu = ChatMenuFakes()
        let (store, _) = await opened(menu: menu)
        store.send(.menu(.confirmDelete))
        #expect(await waitUntil { menu.actions.deletes.waitingCount == 1 && store.state.menu.isDeleting })
        store.send(.menu(.open))
        store.send(.menu(.openHistory))
        #expect(await waitUntil { store.state.menu.history != nil })
        #expect(!store.state.menu.isPresented)
    }

    @Test("서버 402와 외부 진입은 열린 메뉴 시트를 닫는다")
    func menuSheetClosedByOthers() async {
        let menu = ChatMenuFakes()
        let (store, _) = await opened(menu: menu)
        let id = store.state.composer.blocks.last?.id ?? 0
        store.send(.composer(.editBlock(id: id, text: "문을 연다")))
        store.send(.send)
        #expect(await waitUntil { streams.calls.waitingCount == 1 })
        // 생성 중에도 메뉴 시트를 열 수 있어 402가 그 위로 옵니다.
        store.send(.menu(.open))
        #expect(await waitUntil { store.state.menu.isPresented })
        streams.calls.resolve(.success(.rejected(status: 402, error: .server(status: 402, code: nil, requestId: nil))))
        #expect(await waitUntil { store.state.shortage.isPresented && !store.state.menu.isPresented })

        store.send(.shortage(.close))
        #expect(await waitUntil { !store.state.shortage.isPresented })
        store.send(.menu(.open))
        #expect(await waitUntil { store.state.menu.isPresented })
        store.send(.dismissForExternalEntry)
        #expect(await waitUntil { !store.state.menu.isPresented })
    }

    // MARK: 이프 내역

    @Test("내역은 열 때마다 첫 페이지부터 읽고 닫으면 읽던 조회를 버린다")
    func history() async {
        let menu = ChatMenuFakes()
        let (store, _) = await opened(menu: menu)
        store.send(.menu(.openHistory))
        #expect(await waitUntil { menu.transactions.calls.waitingCount == 1 })
        // 조회 호출은 앞서 보낸 Event가 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.menu.history?.content == .loading)
        menu.transactions.calls.resolve(.success(CreditTransactionPage(items: [], nextCursor: nil)))
        #expect(await waitUntil { if case .loaded = store.state.menu.history?.content { true } else { false } })

        store.send(.menu(.history(.refresh)))
        #expect(await waitUntil { menu.transactions.calls.waitingCount == 1 })
        await store.awaitDispatchedEvents()
        #expect(store.state.menu.historyRefreshCount == 1)

        store.send(.menu(.closeHistory))
        // 읽던 새로고침은 취소되어 늦은 응답이 닫은 내역을 되살리지 않습니다.
        #expect(await waitUntil { store.state.menu.history == nil && menu.transactions.calls.waitingCount == 0 })

        store.send(.menu(.openHistory))
        #expect(await waitUntil { menu.transactions.calls.waitingCount == 1 })
        await store.awaitDispatchedEvents()
        #expect(menu.transactions.cursors == [nil, nil, nil])
        #expect(store.state.menu.history?.content == .loading)
    }

    @Test("내역을 닫으면 그 뒤로 내역이 열린 상태를 다시 내보내지 않는다")
    func closeHistoryPublishesClosedFirst() async {
        let menu = ChatMenuFakes()
        let (store, _) = await opened(menu: menu)
        store.send(.menu(.openHistory))
        #expect(await waitUntil { menu.transactions.calls.waitingCount == 1 })
        menu.transactions.calls.resolve(.success(CreditTransactionPage(items: [], nextCursor: nil)))
        #expect(await waitUntil { if case .loaded = store.state.menu.history?.content { true } else { false } })

        // 시트는 바깥 탭으로 닫히며 바인딩을 끈 뒤 화면을 다시 그립니다. 그때 내역이 아직 열린 상태로 보이면 시트를 다시 띄웁니다.
        let published = PublishedValues { store.state.menu.history != nil }
        store.send(.menu(.closeHistory))
        #expect(await waitUntil { store.state.menu.history == nil })
        await store.awaitDispatchedEvents()
        #expect(published.values.first == false)
        #expect(!published.values.contains(true))
    }

    @Test("시스템이 닫은 시트는 Store가 닫힘을 반영하기 전에도 닫힌 것으로 읽고, 반영 전에 다시 열면 그대로 연다")
    func dismissedSheetStaysClosedUntilReopened() async {
        let (store, _) = await opened(menu: ChatMenuFakes())
        store.send(.menu(.open))
        #expect(await waitUntil { store.state.menu.isPresented })
        var dismissal = ChatSheetDismissal()
        #expect(dismissal.isPresented(.menu, in: store.state))

        // 닫기는 대기열을 거치므로 Store는 아직 열린 상태입니다. 그사이 다시 그려도 닫힌 것으로 읽어야 시트가 다시 뜨지 않습니다.
        dismissal.dismiss(.menu, in: store.state)
        store.send(ChatRoomSheet.menu.close)
        #expect(store.state.menu.isPresented)
        #expect(!dismissal.isPresented(.menu, in: store.state))

        // 닫힘과 다시 열기가 화면이 그리기 전에 연달아 반영돼도 다시 연 시트는 엽니다.
        let serial = store.state.sheetSerial
        store.send(.menu(.open))
        #expect(await waitUntil { store.state.sheetSerial == serial + 1 })
        await store.awaitDispatchedEvents()
        #expect(store.state.menu.isPresented)
        #expect(dismissal.isPresented(.menu, in: store.state))
    }

    @Test("닫은 시트만 닫힌 것으로 읽고 함께 떠 있는 다른 시트는 그대로 둔다")
    func dismissalKeepsOtherSheet() {
        var state = ChatRoomState()
        state.menu.history = CreditHistoryState()
        state.settings.sheet = .response
        var dismissal = ChatSheetDismissal()
        dismissal.dismiss(.history, in: state)
        #expect(!dismissal.isPresented(.history, in: state))
        #expect(dismissal.isPresented(.settings(.response), in: state))
        #expect(!dismissal.isPresented(.settings(.settings), in: state))
    }

    // MARK: 새 채팅, 공유, 신고, 삭제

    @Test("새 채팅은 같은 스토리로 만들어 방을 바꾸고, 실패하면 진행을 풀고 알린다")
    func newChat() async {
        let menu = ChatMenuFakes()
        let (store, effects) = await opened(menu: menu)
        store.send(.menu(.newChat))
        #expect(await waitUntil { menu.actions.starts.waitingCount == 1 && store.state.menu.isStartingNewChat })
        #expect(menu.actions.startedStoryIds == ["story-1"])
        menu.actions.starts.resolve(.failure(.network))
        #expect(await waitUntil { effects.received == [.newChatFailed] && !store.state.menu.isStartingNewChat })

        store.send(.menu(.newChat))
        #expect(await waitUntil { menu.actions.starts.waitingCount == 1 })
        menu.actions.starts.resolve(.success("chat-2"))
        #expect(await waitUntil { effects.received.last == .openChat(chatId: "chat-2") })
    }

    @Test("차단한 작성자의 스토리라 새 채팅을 거절하면 이 방에 남기고 이유를 알린다")
    func newChatAuthorBlocked() async {
        let menu = ChatMenuFakes()
        let (store, effects) = await opened(menu: menu)
        store.send(.menu(.newChat))
        #expect(await waitUntil { menu.actions.starts.waitingCount == 1 })
        menu.actions.starts.resolve(.failure(.server(status: 404, code: "AUTHOR_BLOCKED", requestId: nil)))
        #expect(await waitUntil { effects.received == [.newChatAuthorBlocked] && !store.state.menu.isStartingNewChat })
        #expect(store.state.content == .room)
    }

    @Test("참조 스토리가 없으면 새 채팅과 신고를 보내지 않는다")
    func noStory() async {
        let menu = ChatMenuFakes()
        let (store, _) = await opened(chatDetail(turns: [turn(1)], storyTitle: nil), menu: menu)
        store.send(.menu(.newChat))
        store.send(.menu(.report))
        await store.awaitDispatchedEvents()
        #expect(menu.actions.startedStoryIds.isEmpty)
        #expect(!store.state.report.isPresented)
    }

    @Test("공유는 발급한 링크와 턴 수를 담은 글을 넘기고, 실패하면 알린다")
    func share() async {
        let menu = ChatMenuFakes()
        let (store, effects) = await opened(menu: menu)
        store.send(.menu(.share))
        #expect(await waitUntil { menu.actions.shares.waitingCount == 1 && store.state.menu.isSharing })
        #expect(analytics.names.last == "client_chat_shareButton_clicked")
        menu.actions.shares.resolve(.success("s-1"))
        #expect(
            await waitUntil {
                effects.received == [
                    .share(
                        ChatShareMessage(
                            title: "스토리",
                            text: "「스토리」에 제 선택을 좀 섞어봤어요.\n\n2턴 뒤에 어떻게 됐냐면요… 👀\n\n링크: https://manyak.app/share/s-1"
                        )
                    )
                ]
            }
        )
        #expect(!store.state.menu.isSharing)

        store.send(.menu(.share))
        #expect(await waitUntil { menu.actions.shares.waitingCount == 1 })
        menu.actions.shares.resolve(.failure(.network))
        #expect(await waitUntil { effects.received.last == .shareFailed })
    }

    @Test("턴이 없는 방은 이야기 소개 글을 넘긴다")
    func sharePrologue() async {
        let menu = ChatMenuFakes()
        let (store, effects) = await opened(chatDetail(turns: []), menu: menu)
        store.send(.menu(.share))
        #expect(await waitUntil { menu.actions.shares.waitingCount == 1 })
        menu.actions.shares.resolve(.success("s-1"))
        #expect(
            await waitUntil {
                effects.received == [
                    .share(
                        ChatShareMessage(
                            title: "스토리",
                            text: "「스토리」에 들어와 봤어요.\n\n어떤 이야기냐면요… 👀\n\n링크: https://manyak.app/share/s-1"
                        )
                    )
                ]
            }
        )
    }

    @Test("신고는 참조 스토리의 신고 시트를 연다")
    func report() async {
        let menu = ChatMenuFakes()
        let (store, _) = await opened(menu: menu)
        store.send(.menu(.report))
        #expect(await waitUntil { store.state.report.isPresented })
    }

    @Test("삭제는 확인 뒤 방을 잠그고, 성공하면 방을 떠나며 실패하면 잠금을 풀고 알린다")
    func delete() async {
        let menu = ChatMenuFakes()
        let (store, effects) = await opened(menu: menu)
        store.send(.menu(.delete))
        #expect(await waitUntil { store.state.menu.isDeleteConfirmPresented })
        // 알림창이 닫히며 보낸 취소가 확정보다 먼저 와도 삭제는 진행합니다.
        store.send(.menu(.cancelDelete))
        store.send(.menu(.confirmDelete))
        #expect(await waitUntil { menu.actions.deletes.waitingCount == 1 && store.state.menu.isDeleting })
        #expect(!store.state.menu.isDeleteConfirmPresented)
        menu.actions.deletes.resolve(.failure(.network))
        #expect(await waitUntil { effects.received == [.deleteFailed] && !store.state.menu.isDeleting })

        store.send(.menu(.confirmDelete))
        #expect(await waitUntil { menu.actions.deletes.waitingCount == 1 })
        menu.actions.deletes.resolve(.success(()))
        #expect(await waitUntil { effects.received.last == .deleted })
    }

    @Test("새 채팅을 만드는 동안에는 삭제를 시작하지 않는다")
    func deleteWaitsForNewChat() async {
        let menu = ChatMenuFakes()
        let (store, _) = await opened(menu: menu)
        store.send(.menu(.newChat))
        #expect(await waitUntil { menu.actions.starts.waitingCount == 1 && store.state.menu.isStartingNewChat })
        store.send(.menu(.delete))
        store.send(.menu(.confirmDelete))
        await store.awaitDispatchedEvents()
        #expect(!store.state.menu.isDeleteConfirmPresented)
        #expect(!store.state.menu.isDeleting)
        #expect(menu.actions.deletes.waitingCount == 0)
    }

    @Test("외부 진입은 이프 부족 시트, 내역과 삭제 확인을 닫는다")
    func externalEntry() async {
        let menu = ChatMenuFakes()
        let (store, _) = await opened(menu: menu)
        store.send(.shortage(.open))
        store.send(.menu(.openHistory))
        store.send(.menu(.delete))
        #expect(
            await waitUntil {
                store.state.shortage.isPresented && store.state.menu.history != nil
                    && store.state.menu.isDeleteConfirmPresented
            }
        )
        store.send(.dismissForExternalEntry)
        #expect(
            await waitUntil {
                !store.state.shortage.isPresented && store.state.menu.history == nil
                    && !store.state.menu.isDeleteConfirmPresented
            }
        )
    }
}

/// Store의 `state`가 바뀔 때마다 바뀐 뒤의 값을 차례로 모읍니다. 화면이 다시 그려지며 읽는 값과 같습니다.
@MainActor
private final class PublishedValues<Value> {
    private(set) var values: [Value] = []
    private let read: @MainActor () -> Value

    init(_ read: @escaping @MainActor () -> Value) {
        self.read = read
        track()
    }

    private func track() {
        withObservationTracking {
            _ = read()
        } onChange: { [weak self] in
            // 바뀌기 직전에 불리므로 바뀐 값은 다음 차례에 읽습니다.
            Task { @MainActor [weak self] in
                guard let self else { return }
                values.append(read())
                track()
            }
        }
    }
}
