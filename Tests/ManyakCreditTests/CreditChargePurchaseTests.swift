import Foundation
import ManyakAnalytics
import ManyakCommon
import ManyakNavigation
import ManyakTesting
import Testing

@testable import ManyakCredit

@MainActor
@Suite("이프 충전 Store의 구매 탭")
struct CreditChargePurchaseTests {
    private let harness = PurchaseHarness()
    private let analytics = AnalyticsLog()

    private func makeStore(initialTab: CreditChargeTab = .purchase) -> CreditChargeStore {
        CreditChargeStore(
            initialTab: initialTab,
            members: FakeMemberCredit(MemberCredit(balance: 100, attendedToday: true)),
            policy: StubPolicy(.sample),
            attendance: FakeAttendanceClaimer(),
            transactions: FakeCreditTransactionReader(),
            purchases: harness.purchases,
            refreshLimiter: MemberCreditRefreshLimiter(clock: harness.clock),
            analytics: analytics
        )
    }

    /// 화면을 열어 상품까지 받은 Store입니다. 결과 안내를 모으는 작업도 함께 돌려줍니다.
    private func loadedStore() async -> (CreditChargeStore, PurchaseNoticeLog) {
        let store = makeStore()
        let effects = PurchaseNoticeLog(store)
        store.send(.appeared)
        #expect(await waitUntil { if case .loaded = store.state.offers { true } else { false } })
        return (store, effects)
    }

    @Test("처음 보일 때 상품을 읽고, 실패하면 다시 시도로 다시 읽는다")
    func loadsOffers() async throws {
        harness.products.immediateResult = .failure(.network)
        let store = makeStore()
        #expect(store.state.offers == .loading)
        store.send(.appeared)
        #expect(await waitUntil { store.state.offers == .failed })

        harness.products.immediateResult = .success(.sample)
        store.send(.retryOffers)
        #expect(
            await waitUntil { if case .loaded(let offers) = store.state.offers { offers.count == 3 } else { false } }
        )
    }

    @Test("결제 시트가 떠 있는 동안 다른 가격 버튼을 눌러도 결제를 하나만 시작하고, 취소는 안내 없이 잠금을 푼다")
    func cancelledPurchase() async throws {
        let (store, effects) = await loadedStore()
        store.send(.purchase(productID: "p2"))
        store.send(.purchase(productID: "p1"))
        #expect(await waitUntil { harness.billing.purchases.waitingCount == 1 })
        #expect(store.state.purchase == .paying(productID: "p2"))
        try await Task.sleep(for: .milliseconds(50))
        #expect(harness.billing.purchases.callCount == 1)

        harness.billing.purchases.resolve(.success(.cancelled))
        #expect(await waitUntil { store.state.purchase == .idle })
        #expect(effects.notices.isEmpty)
        #expect(harness.crediting.calls.callCount == 0)
    }

    @Test("결제를 마치면 적립 대기로 바꾸고 서버가 받은 뒤에만 적립 총량을 안내한다")
    func creditedPurchase() async throws {
        let (store, effects) = await loadedStore()
        store.send(.purchase(productID: "p2"))
        #expect(await waitUntil { harness.billing.purchases.waitingCount == 1 })
        harness.billing.purchases.resolve(.success(.purchased(harness.transaction(1))))
        #expect(await waitUntil { store.state.purchase == .crediting(productID: "p2") })
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        #expect(effects.notices.isEmpty)
        #expect(harness.billing.finished.isEmpty)

        harness.crediting.calls.resolve(.success(()))
        #expect(await waitUntil { effects.notices == [.credited(totalCredits: 5_000)] })
        #expect(await waitUntil { store.state.purchase == .idle })
        #expect(harness.billing.finished == [1])
        // 구매 탭이 알렸으므로 앱 전체 안내는 내지 않습니다.
        #expect(harness.announced.isEmpty)
    }

    @Test("승인 대기, 서버 거절과 결제 실패는 각각 안내하고 잠금을 푼다", arguments: ["pending", "rejected", "failed"])
    func otherResults(kind: String) async throws {
        let (store, effects) = await loadedStore()
        store.send(.purchase(productID: "p1"))
        #expect(await waitUntil { harness.billing.purchases.waitingCount == 1 })
        switch kind {
        case "pending":
            harness.billing.purchases.resolve(.success(.pending))
            #expect(await waitUntil { effects.notices == [.pending] })
        case "rejected":
            harness.billing.purchases.resolve(.success(.purchased(harness.transaction(2, product: "p1"))))
            #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
            harness.crediting.calls.resolve(.failure(PurchaseHarness.badRequest))
            #expect(await waitUntil { effects.notices == [.rejected] })
            #expect(harness.billing.finished.isEmpty)
        default:
            harness.billing.purchases.resolve(.success(.failed))
            #expect(await waitUntil { effects.notices == [.failed] })
        }
        #expect(await waitUntil { store.state.purchase == .idle })
    }

    @Test("구매 탭 선택도 다른 탭처럼 tab=purchase로 탭 이벤트를 보낸다")
    func purchaseTabAnalytics() async throws {
        let store = makeStore(initialTab: .freeCharge)
        store.send(.selectTab(.purchase))
        #expect(await waitUntil { store.state.selectedTab == .purchase })
        store.send(.selectTab(.history))
        #expect(await waitUntil { store.state.selectedTab == .history })
        #expect(
            analytics.events == [
                AnalyticsEvent("client_creditCharge_tab_selected", ["tab": "purchase"]),
                AnalyticsEvent("client_creditCharge_tab_selected", ["tab": "history"]),
            ]
        )
    }
}

/// Store의 구매 안내를 모읍니다.
@MainActor
private final class PurchaseNoticeLog {
    private(set) var notices: [PurchaseNotice] = []
    private var task: Task<Void, Never>?

    init(_ store: CreditChargeStore) {
        task = Task { [weak self] in
            for await effect in store.effects() {
                if case .purchase(let notice) = effect {
                    self?.notices.append(notice)
                }
            }
        }
    }

    deinit {
        task?.cancel()
    }
}
