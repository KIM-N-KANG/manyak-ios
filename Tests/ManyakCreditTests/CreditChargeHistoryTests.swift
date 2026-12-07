import Foundation
import ManyakCommon
import ManyakDesignSystem
import ManyakNavigation
import ManyakTesting
import Testing

@testable import ManyakCredit

@MainActor
@Suite("이프 충전 Store의 내역 탭")
struct CreditChargeHistoryTests {
    private let clock = ManualClock()
    private let members = FakeMemberCredit()
    private let transactions = FakeCreditTransactionReader()
    private let analytics = AnalyticsLog()

    private func makeStore(initialTab: CreditChargeTab = .history) -> CreditChargeStore {
        CreditChargeStore(
            initialTab: initialTab,
            members: members,
            policy: StubPolicy(.sample),
            attendance: FakeAttendanceClaimer(),
            transactions: transactions,
            purchases: PurchaseHarness().purchases,
            refreshLimiter: MemberCreditRefreshLimiter(clock: clock),
            analytics: analytics
        )
    }

    /// 화면을 열어 회원 정보와 내역 첫 페이지를 받은 Store입니다.
    private func loadedStore(_ page: CreditTransactionPage) async -> CreditChargeStore {
        let store = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { members.refreshes.waitingCount == 1 && transactions.calls.waitingCount == 1 })
        members.refreshes.resolve(.success(MemberCredit(balance: 100, attendedToday: false)))
        transactions.calls.resolve(.success(page))
        #expect(await waitUntil { store.state.history.content == .loaded(loadedList(page)) })
        return store
    }

    @Test("처음 보일 때 탭과 관계없이 첫 페이지를 커서 없이 한 번만 읽는다", arguments: [CreditChargeTab.freeCharge, .history])
    func firstLoad(initialTab: CreditChargeTab) async throws {
        let store = makeStore(initialTab: initialTab)
        #expect(store.state.history.content == .loading)

        store.send(.appeared)
        store.send(.disappeared)
        store.send(.appeared)
        #expect(await waitUntil { transactions.calls.waitingCount == 1 })
        transactions.calls.resolve(.success(.page([.reward(700)], next: nil)))

        #expect(await waitUntil { store.state.history.items == [.reward(700)] })
        #expect(transactions.cursors == [nil])
        // 처음 탭은 사용자가 고른 것이 아니라 탭 선택으로 기록하지 않습니다.
        #expect(analytics.events.map(\.name) == ["client_creditCharge_viewed"])
    }

    @Test("첫 조회가 실패하면 목록 자리에서 다시 시도하고 그동안 골격으로 돌아간다")
    func firstLoadFails() async throws {
        let store = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { transactions.calls.waitingCount == 1 })
        transactions.calls.resolve(.failure(.network))
        #expect(await waitUntil { store.state.history.content == .failed })

        store.send(.retryHistory)

        #expect(await waitUntil { store.state.history.content == .loading })
        #expect(await waitUntil { transactions.calls.waitingCount == 1 })
        transactions.calls.resolve(.success(.page([], next: nil)))
        #expect(await waitUntil { store.state.history.items == [] })
        #expect(transactions.cursors == [nil, nil])
    }

    @Test("목록 끝에 닿으면 받은 커서를 그대로 넘겨 이어 읽고 마지막 페이지 뒤에는 읽지 않는다")
    func nextPage() async throws {
        let store = await loadedStore(.page([.spend(20)], next: "c2"))

        store.send(.reachHistoryEnd)
        store.send(.reachHistoryEnd)
        #expect(await waitUntil { transactions.calls.waitingCount == 1 })
        transactions.calls.resolve(.success(.page([.spend(50)], next: nil)))

        #expect(await waitUntil { store.state.history.items == [.spend(20), .spend(50)] })
        store.send(.reachHistoryEnd)
        try await Task.sleep(for: .milliseconds(50))
        #expect(transactions.cursors == [nil, CreditHistoryCursor("c2")])
    }

    @Test("다음 페이지가 실패하면 기존 목록을 두고 자동 요청을 멈춘 뒤 다시 시도로만 읽는다")
    func nextPageFails() async throws {
        let store = await loadedStore(.page([.spend(20)], next: "c2"))

        store.send(.reachHistoryEnd)
        #expect(await waitUntil { transactions.calls.waitingCount == 1 })
        transactions.calls.resolve(.failure(.network))
        #expect(await waitUntil { store.state.history.tail == .failed })
        #expect(store.state.history.items == [.spend(20)])

        store.send(.reachHistoryEnd)
        try await Task.sleep(for: .milliseconds(50))
        #expect(transactions.calls.callCount == 2)

        store.send(.retryHistoryMore)
        #expect(await waitUntil { transactions.calls.waitingCount == 1 })
        transactions.calls.resolve(.success(.page([.spend(50)], next: nil)))
        #expect(await waitUntil { store.state.history.items == [.spend(20), .spend(50)] })
        #expect(transactions.cursors == [nil, CreditHistoryCursor("c2"), CreditHistoryCursor("c2")])
    }

    @Test("내역의 당겨서 새로고침은 회원 정보와 첫 페이지를 읽고 응답까지 목록을 둔 뒤 첫 페이지 하나로 바꾼다")
    func pullToRefresh() async throws {
        let store = await loadedStore(.page([.spend(20)], next: "c2"))
        store.send(.reachHistoryEnd)
        #expect(await waitUntil { transactions.calls.waitingCount == 1 })
        transactions.calls.resolve(.success(.page([.spend(50)], next: "c3")))
        #expect(await waitUntil { store.state.history.items?.count == 2 })
        let before = store.state.finishedPullToRefreshes

        store.send(.pullToRefresh(.history))
        #expect(await waitUntil { members.refreshes.waitingCount == 1 && transactions.calls.waitingCount == 1 })
        #expect(store.state.history.items == [.spend(20), .spend(50)])
        members.refreshes.resolve(.success(MemberCredit(balance: 80, attendedToday: false)))
        #expect(await waitUntil { store.state.finishedPullToRefreshes == before + 1 })
        // 첫 페이지 응답 전에는 새로고침 표시자를 거두지 않습니다.
        #expect(!store.state.hasFinishedPullToRefresh(after: before, on: .history))

        transactions.calls.resolve(.success(.page([.reward(700)], next: "n2")))

        #expect(await waitUntil { store.state.hasFinishedPullToRefresh(after: before, on: .history) })
        #expect(store.state.history.items == [.reward(700)])
        #expect(store.state.balance == 80)
        #expect(transactions.cursors.last == .some(nil))
    }

    @Test("내역 새로고침이 실패하면 보던 목록을 두고 한 번만 안내한다. 회원 정보 실패는 따로 안내하지 않는다")
    func pullToRefreshFails() async throws {
        let store = await loadedStore(.page([.spend(20)], next: nil))
        let effects = EffectLog(store)
        let before = store.state.finishedPullToRefreshes

        store.send(.pullToRefresh(.history))
        #expect(await waitUntil { members.refreshes.waitingCount == 1 && transactions.calls.waitingCount == 1 })
        members.refreshes.resolve(.failure(.network))
        transactions.calls.resolve(.failure(.network))

        #expect(await waitUntil { store.state.hasFinishedPullToRefresh(after: before, on: .history) })
        #expect(await waitUntil { effects.received == [.refreshFailed] })
        try await Task.sleep(for: .milliseconds(50))
        #expect(effects.received == [.refreshFailed])
        #expect(store.state.history.items == [.spend(20)])
        #expect(store.state.balance == 100)
    }

    @Test("내역이 먼저 끝나도 회원 정보 응답까지 표시자를 두고, 회원 정보만 실패하면 따로 안내하지 않는다")
    func historyFinishesFirst() async throws {
        let store = await loadedStore(.page([.spend(20)], next: nil))
        let effects = EffectLog(store)
        let before = store.state.finishedPullToRefreshes

        store.send(.pullToRefresh(.history))
        #expect(await waitUntil { members.refreshes.waitingCount == 1 && transactions.calls.waitingCount == 1 })
        transactions.calls.resolve(.success(.page([.reward(700)], next: nil)))
        #expect(await waitUntil { store.state.history.items == [.reward(700)] })
        #expect(!store.state.hasFinishedPullToRefresh(after: before, on: .history))

        members.refreshes.resolve(.failure(.network))

        #expect(await waitUntil { store.state.hasFinishedPullToRefresh(after: before, on: .history) })
        try await Task.sleep(for: .milliseconds(50))
        #expect(effects.received.isEmpty)
        #expect(store.state.balance == 100)
    }

    @Test("무료 충전 탭의 표시자는 내역 탭에서 시작한 다시 읽기를 기다리지 않는다")
    func freeChargeRefreshIgnoresHistoryRefresh() async throws {
        let store = await loadedStore(.page([.spend(20)], next: nil))
        store.send(.pullToRefresh(.history))
        #expect(await waitUntil { members.refreshes.waitingCount == 1 && transactions.calls.waitingCount == 1 })
        members.refreshes.resolve(.success(MemberCredit(balance: 80, attendedToday: false)))
        #expect(await waitUntil { store.state.finishedPullToRefreshes == 1 })

        store.send(.selectTab(.freeCharge))
        store.send(.pullToRefresh(.freeCharge))
        #expect(await waitUntil { members.refreshes.waitingCount == 1 })
        members.refreshes.resolve(.success(MemberCredit(balance: 90, attendedToday: false)))

        #expect(await waitUntil { store.state.hasFinishedPullToRefresh(after: 1, on: .freeCharge) })
        #expect(!store.state.hasFinishedPullToRefresh(after: 1, on: .history))
    }

    @Test("무료 충전 탭의 당겨서 새로고침은 내역을 다시 읽지 않는다")
    func freeChargeRefreshSkipsHistory() async throws {
        let store = await loadedStore(.page([.spend(20)], next: nil))

        store.send(.pullToRefresh(.freeCharge))
        #expect(await waitUntil { members.refreshes.waitingCount == 1 })
        members.refreshes.resolve(.success(MemberCredit(balance: 80, attendedToday: false)))
        #expect(await waitUntil { store.state.hasFinishedPullToRefresh(after: 0, on: .freeCharge) })

        #expect(transactions.calls.callCount == 1)
    }

    @Test("포그라운드 복귀는 회원 정보만 다시 읽고 내역은 다시 읽지 않는다")
    func foregroundSkipsHistory() async throws {
        let store = await loadedStore(.page([.spend(20)], next: nil))

        clock.advance(by: .seconds(6))
        store.send(.enteredBackground)
        store.send(.becameActive)
        #expect(await waitUntil { members.refreshes.waitingCount == 1 })

        #expect(transactions.calls.callCount == 1)
    }

    @Test("화면이 스택에서 빠져 Store가 사라지면 진행 중인 내역 조회를 취소한다")
    func leavingCancelsRead() async throws {
        var store: CreditChargeStore? = makeStore()
        store?.send(.appeared)
        #expect(await waitUntil { transactions.calls.waitingCount == 1 })

        store = nil

        #expect(await waitUntil { transactions.calls.waitingCount == 0 })
        #expect(!transactions.calls.resolve(.success(.page([.spend(20)], next: nil))))
    }

    @Test("목록 표시 값은 사유 라벨, 날짜 줄, 부호와 다음 페이지 자리를 내역 상태에서 옮긴다")
    func listModel() async throws {
        let store = await loadedStore(.page([.reward(700), .spend(20)], next: "c2"))

        let model = ManyakCreditHistoryListModel(store.state.history)

        let rows = [
            ManyakCreditHistoryRowModel(
                reason: "출석 체크 보상",
                subtitle: nil,
                dateLine: "2026-11-29 · 2026-12-29 만료",
                amount: "+700",
                isEarned: true
            ),
            ManyakCreditHistoryRowModel(
                reason: "채팅 전송",
                subtitle: "삭제된 스토리",
                dateLine: "2026-11-29",
                amount: "-20",
                isEarned: false
            ),
        ]
        #expect(model == .loaded(rows: rows, tail: .idle, loadsMoreAtEnd: true))
    }

    @Test(
        "목록 표시 값은 첫 조회, 실패, 빈 목록, 마지막 페이지와 다음 페이지 자리를 내역 상태대로 옮긴다",
        arguments: [
            ([], ManyakCreditHistoryListModel.loading),
            ([.loadFailed], .failed),
            ([.loaded(.page([], next: nil))], .loaded(rows: [], tail: .idle, loadsMoreAtEnd: false)),
            ([.loaded(.page([.spend(20)], next: nil))], .loaded(rows: [.spent20], tail: .idle, loadsMoreAtEnd: false)),
            (
                [.loaded(.page([.spend(20)], next: "c2")), .moreStarted],
                .loaded(rows: [.spent20], tail: .loading, loadsMoreAtEnd: false)
            ),
            (
                [.loaded(.page([.spend(20)], next: "c2")), .moreStarted, .moreFailed],
                .loaded(rows: [.spent20], tail: .failed, loadsMoreAtEnd: false)
            ),
            (
                [.loaded(.page([.spend(20)], next: "c2")), .refreshStarted],
                .loaded(rows: [.spent20], tail: .idle, loadsMoreAtEnd: false)
            ),
        ] as [([CreditHistoryEvent], ManyakCreditHistoryListModel)]
    )
    func listModelStates(events: [CreditHistoryEvent], expected: ManyakCreditHistoryListModel) {
        let state = events.reduce(CreditHistoryState()) { $0.reduced($1) }

        #expect(ManyakCreditHistoryListModel(state) == expected)
    }

    @Test(
        "당겨서 새로고침을 두는 내역 행 표시는 행이 하나 이상 그려진 목록에서만 켜진다",
        arguments: [
            ([], false),
            ([.loadFailed], false),
            ([.loaded(.page([], next: nil))], false),
            ([.loaded(.page([.spend(20)], next: nil))], true),
            ([.loaded(.page([.spend(20)], next: "c2")), .refreshStarted], true),
        ] as [([CreditHistoryEvent], Bool)]
    )
    func showsRows(events: [CreditHistoryEvent], expected: Bool) {
        let state = events.reduce(CreditHistoryState()) { $0.reduced($1) }

        #expect(ManyakCreditHistoryListModel(state).showsRows == expected)
    }
}

/// 첫 페이지 하나를 받은 목록입니다. 목록 값은 내역 상태만 만들 수 있어 같은 전이로 만듭니다.
private func loadedList(_ page: CreditTransactionPage) -> CreditHistoryState.List {
    guard case .loaded(let list) = CreditHistoryState().reduced(.loaded(page)).content else {
        preconditionFailure("첫 페이지를 받은 상태는 목록입니다.")
    }
    return list
}

extension CreditHistoryState {
    fileprivate var items: [CreditTransaction]? {
        guard case .loaded(let list) = content else { return nil }
        return list.items
    }

    fileprivate var tail: Tail? {
        guard case .loaded(let list) = content else { return nil }
        return list.tail
    }
}

extension ManyakCreditHistoryRowModel {
    fileprivate static let spent20 = ManyakCreditHistoryRowModel(
        reason: "채팅 전송",
        subtitle: "삭제된 스토리",
        dateLine: "2026-11-29",
        amount: "-20",
        isEarned: false
    )
}

extension CreditTransactionPage {
    fileprivate static func page(_ items: [CreditTransaction], next: String?) -> CreditTransactionPage {
        CreditTransactionPage(items: items, nextCursor: next.map(CreditHistoryCursor.init))
    }
}

extension CreditTransaction {
    /// KST 2026-11-29에 적립한 출석 보상입니다. 30일 뒤 만료됩니다.
    fileprivate static func reward(_ amount: Int) -> CreditTransaction {
        CreditTransaction(
            type: .earn,
            reason: .attendanceReward,
            amount: amount,
            title: nil,
            createdAt: Date(timeIntervalSince1970: 1_795_900_000),
            expiresAt: Date(timeIntervalSince1970: 1_795_900_000 + 30 * 86_400)
        )
    }

    /// KST 2026-11-29에 지워진 스토리에서 쓴 채팅 전송입니다.
    fileprivate static func spend(_ amount: Int) -> CreditTransaction {
        CreditTransaction(
            type: .spend,
            reason: .chatTurn,
            amount: amount,
            title: nil,
            createdAt: Date(timeIntervalSince1970: 1_795_900_000),
            expiresAt: nil
        )
    }
}
