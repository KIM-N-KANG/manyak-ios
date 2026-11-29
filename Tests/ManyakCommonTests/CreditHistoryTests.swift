import Foundation
import ManyakCommon
import ManyakTesting
import Testing

@MainActor
@Suite("이프 내역 절차")
struct CreditHistoryTests {
    private let reader = FakeCreditTransactionReader()

    private func row(_ amount: Int) -> CreditTransaction {
        CreditTransaction(
            type: .earn,
            reason: .attendanceReward,
            amount: amount,
            title: nil,
            createdAt: Date(timeIntervalSince1970: 1_800_000_000),
            expiresAt: nil
        )
    }

    private func page(_ amounts: [Int], next: String?) -> CreditTransactionPage {
        CreditTransactionPage(items: amounts.map(row), nextCursor: next.map(CreditHistoryCursor.init))
    }

    private func loadedStore(first: CreditTransactionPage) async -> HistoryStore {
        let store = HistoryStore(controller: CreditHistoryController(reader: reader))
        store.send(.history(.load))
        _ = await waitUntil { reader.calls.waitingCount == 1 }
        reader.calls.resolve(.success(first))
        _ = await waitUntil { store.state.history.list != nil }
        return store
    }

    @Test("첫 페이지를 받으면 목록이 되고 다음 페이지는 받은 커서를 그대로 보낸다")
    func loadsPagesWithServerCursor() async {
        let store = await loadedStore(first: page([1, 2], next: "opaque+/=="))

        store.send(.history(.reachEnd))
        #expect(await waitUntil { reader.calls.waitingCount == 1 })
        reader.calls.resolve(.success(page([3], next: nil)))

        #expect(await waitUntil { store.state.history.list?.items.map(\.amount) == [1, 2, 3] })
        #expect(reader.cursors == [nil, CreditHistoryCursor("opaque+/==")])
        #expect(store.state.history.list?.loadsMoreAtEnd == false)
    }

    @Test("첫 조회 실패는 목록 자리의 실패이고 다시 시도하면 첫 페이지를 읽는다")
    func firstLoadFailure() async {
        let store = HistoryStore(controller: CreditHistoryController(reader: reader))
        store.send(.history(.load))
        #expect(await waitUntil { reader.calls.waitingCount == 1 })
        reader.calls.resolve(.failure(.network))
        #expect(await waitUntil { store.state.history.content == .failed })

        store.send(.history(.refresh))
        store.send(.history(.load))

        #expect(await waitUntil { store.state.history.content == .loading && reader.calls.waitingCount == 1 })
        #expect(reader.cursors == [nil, nil])
        #expect(store.effectsReceived.isEmpty)
    }

    @Test("다음 페이지 실패는 기존 목록을 유지하고 끝에 닿아도 다시 읽지 않으며 재시도만 같은 커서로 읽는다")
    func loadMoreFailureStopsAutomaticRequests() async {
        let store = await loadedStore(first: page([1], next: "c1"))
        store.send(.history(.reachEnd))
        #expect(await waitUntil { reader.calls.waitingCount == 1 })
        reader.calls.resolve(.failure(.server(status: 500, code: nil, requestId: nil)))
        #expect(await waitUntil { store.state.history.list?.tail == .failed })

        store.send(.history(.reachEnd))
        #expect(await waitUntil(timeout: .milliseconds(200)) { reader.calls.callCount == 3 } == false)
        store.send(.history(.retryMore))

        #expect(await waitUntil { reader.calls.waitingCount == 1 })
        #expect(store.state.history.list?.items.map(\.amount) == [1])
        #expect(reader.cursors == [nil, CreditHistoryCursor("c1"), CreditHistoryCursor("c1")])
    }

    @Test("다시 읽기가 실패하면 보던 목록과 커서를 그대로 두고 실패를 한 번 알린다")
    func refreshFailureKeepsList() async {
        let store = await loadedStore(first: page([1, 2], next: "c1"))

        store.send(.history(.refresh))
        #expect(await waitUntil { store.state.history.list?.isRefreshing == true && reader.calls.waitingCount == 1 })
        reader.calls.resolve(.failure(.network))

        #expect(await waitUntil { store.effectsReceived == [.refreshFailed] })
        #expect(store.state.history.list?.isRefreshing == false)
        #expect(store.state.history.list?.items.map(\.amount) == [1, 2])
        #expect(store.state.history.list?.nextCursor == CreditHistoryCursor("c1"))
    }

    @Test("다음 페이지 실패 뒤 다시 읽기도 실패하면 끝에 닿아도 실패한 커서를 다시 읽지 않는다")
    func refreshFailureKeepsTailFailure() async {
        let store = await loadedStore(first: page([1], next: "c1"))
        store.send(.history(.reachEnd))
        #expect(await waitUntil { reader.calls.waitingCount == 1 })
        reader.calls.resolve(.failure(.network))
        #expect(await waitUntil { store.state.history.list?.tail == .failed })

        store.send(.history(.refresh))
        #expect(await waitUntil { reader.calls.waitingCount == 1 })
        reader.calls.resolve(.failure(.network))
        #expect(await waitUntil { store.state.history.list?.isRefreshing == false })
        store.send(.history(.reachEnd))

        #expect(await waitUntil(timeout: .milliseconds(200)) { reader.calls.callCount == 4 } == false)
        #expect(store.state.history.list?.tail == .failed)
    }

    @Test("다시 읽기는 읽던 다음 페이지를 취소하고 커서 없는 첫 페이지 하나로 교체한다")
    func refreshReplacesWithFirstPage() async {
        let store = await loadedStore(first: page([1], next: "c1"))
        store.send(.history(.reachEnd))
        #expect(await waitUntil { store.state.history.list?.tail == .loading })

        store.send(.history(.refresh))
        #expect(await waitUntil { reader.calls.callCount == 3 && reader.calls.waitingCount == 1 })
        #expect(reader.calls.resolve(.success(page([9, 8], next: "c2"))))

        #expect(await waitUntil { store.state.history.list?.items.map(\.amount) == [9, 8] })
        #expect(store.state.history.list?.nextCursor == CreditHistoryCursor("c2"))
        #expect(store.state.history.list?.tail == .idle)
        #expect(reader.cursors == [nil, CreditHistoryCursor("c1"), nil])
    }

    @Test("내역을 떠나면 진행 중인 조회를 취소하고 늦은 응답을 반영하지 않는다")
    func leaveDropsLateResponse() async {
        let store = await loadedStore(first: page([1], next: "c1"))
        store.send(.history(.reachEnd))
        #expect(await waitUntil { reader.calls.waitingCount == 1 })

        store.send(.history(.leave))

        #expect(await waitUntil { reader.calls.waitingCount == 0 })
        #expect(reader.calls.resolve(.success(page([2], next: nil))) == false)
        #expect(await waitUntil { store.state.history.list?.tail == .idle })
        #expect(store.state.history.list?.items.map(\.amount) == [1])
    }

    @Test("받은 목록이 있으면 다시 들어와도 첫 페이지를 새로 읽지 않는다")
    func loadSkipsWhenLoaded() async {
        let store = await loadedStore(first: page([1], next: nil))

        store.send(.history(.load))

        #expect(await waitUntil(timeout: .milliseconds(200)) { reader.calls.callCount == 2 } == false)
    }
}

extension CreditHistoryState {
    fileprivate var list: List? {
        if case .loaded(let list) = content { return list }
        return nil
    }
}

/// 내역을 쓰는 화면 Store의 최소 형태입니다.
@MainActor
final class HistoryStore: MviStore<HistoryStore.Intent, HistoryStore.Event, HistoryStore.State, HistoryStore.Effect> {
    enum Intent: Sendable {
        case history(CreditHistoryIntent)
    }

    enum Event: Sendable {
        case history(CreditHistoryEvent)
    }

    struct State {
        var history = CreditHistoryState()
    }

    enum Effect: Equatable, Sendable {
        case refreshFailed
    }

    private let controller: CreditHistoryController
    private(set) var effectsReceived: [Effect] = []

    init(controller: CreditHistoryController) {
        self.controller = controller
        super.init(initialState: State())
        Task { [weak self] in
            guard let stream = self?.effects() else { return }
            for await effect in stream {
                self?.effectsReceived.append(effect)
            }
        }
    }

    override func handle(_ intent: Intent) async {
        switch intent {
        case .history(let historyIntent):
            controller.handle(
                historyIntent,
                state: state.history,
                store: self,
                event: { .history($0) },
                refreshFailed: .refreshFailed
            )
        }
    }

    override nonisolated static func reduce(_ state: State, _ event: Event) -> State {
        var next = state
        switch event {
        case .history(let historyEvent):
            next.history = state.history.reduced(historyEvent)
        }
        return next
    }
}
