import Foundation
import ManyakAnalytics
import ManyakCommon
import ManyakTesting
import Testing

@testable import ManyakCredit

/// 분석 기준이 정한 구매 이벤트의 이름과 프로퍼티입니다. 구현의 이벤트 생성 함수를 쓰지 않고 명세 값을 그대로 적습니다.
private enum Expected {
    static func requested(_ product: String) -> AnalyticsEvent {
        AnalyticsEvent("client_creditCharge_purchase_requested", ["product_id": .string(product)])
    }

    static func succeeded(_ product: String, source: String) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_creditCharge_purchase_requested_succeeded",
            ["product_id": .string(product), "source": .string(source)]
        )
    }

    static func failed(_ product: String, reason: String) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_creditCharge_purchase_requested_failed",
            ["product_id": .string(product), "reason": .string(reason)]
        )
    }
}

@MainActor
@Suite("이프 구매 분석 이벤트")
struct CreditPurchaseAnalyticsTests {
    /// 구매 탭처럼 결제 시트를 띄우고 App Store 결과를 줍니다.
    private func pay(
        _ harness: PurchaseHarness,
        _ product: String,
        result: AppStorePurchaseResult
    ) async -> AppStorePurchaseResult {
        async let paid = harness.purchases.pay(productID: product)
        #expect(await waitUntil { harness.billing.purchases.waitingCount == 1 })
        harness.billing.purchases.resolve(.success(result))
        return await paid
    }

    @Test("결제를 마치고 첫 적립 요청이 200이면 구매 시작과 결제 흐름의 구매 완료를 보낸다")
    func purchaseFlowSucceeded() async throws {
        let harness = PurchaseHarness()
        let transaction = harness.transaction(1, product: "p2")
        _ = await pay(harness, "p2", result: .purchased(transaction))
        #expect(harness.analytics.events == [Expected.requested("p2")])

        async let notice = harness.purchases.creditPurchase(transaction)
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        harness.crediting.calls.resolve(.success(()))
        #expect(await notice == .credited(totalCredits: 5_000))
        #expect(harness.analytics.events == [Expected.requested("p2"), Expected.succeeded("p2", source: "purchase")])
    }

    @Test("결제 시트에서 끝난 취소, 승인 대기, App Store 실패는 사유를 달아 구매 실패로 보낸다")
    func paymentSheetFailures() async throws {
        let cases: [(AppStorePurchaseResult, String)] = [
            (.cancelled, "canceled"), (.pending, "pending"), (.failed, "store_error"),
        ]
        for (result, reason) in cases {
            let harness = PurchaseHarness()
            _ = await pay(harness, "p1", result: result)
            #expect(harness.analytics.events == [Expected.requested("p1"), Expected.failed("p1", reason: reason)])
        }
    }

    @Test("회원 식별자를 몰라 결제를 시작하지 않으면 구매 이벤트를 보내지 않는다")
    func notStartedWithoutMember() async throws {
        let harness = PurchaseHarness()
        harness.member = nil
        #expect(await harness.purchases.pay(productID: "p1") == .failed)
        #expect(harness.analytics.events.isEmpty)
    }

    @Test("서버 400은 구매 실패를 한 번 보내고, 같은 실행의 재전송은 이벤트를 더하지 않는다")
    func rejectedOnce() async throws {
        let harness = PurchaseHarness()
        let transaction = harness.transaction(2, product: "p3")
        _ = await pay(harness, "p3", result: .purchased(transaction))
        async let notice = harness.purchases.creditPurchase(transaction)
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        harness.crediting.calls.resolve(.failure(PurchaseHarness.badRequest))
        #expect(await notice == .rejected)

        harness.billing.unfinished = [transaction]
        await harness.purchases.resendUnfinished()
        #expect(harness.analytics.events == [Expected.requested("p3"), Expected.failed("p3", reason: "rejected")])
    }

    @Test("재전송 한도까지 실패하면 요청이 여러 번이어도 구매 실패는 한 번이고, 뒤늦게 적립되면 재전송의 구매 완료를 보낸다")
    func unconfirmedThenResent() async throws {
        let harness = PurchaseHarness()
        let transaction = harness.transaction(3, product: "p2")
        _ = await pay(harness, "p2", result: .purchased(transaction))
        harness.billing.unfinished = [transaction]
        async let notice = harness.purchases.creditPurchase(transaction)
        for delay in [1, 2] {
            #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
            harness.crediting.calls.resolve(.failure(PurchaseHarness.badGateway))
            #expect(await waitUntil { harness.clock.pendingSleepCount == 1 })
            harness.clock.advance(by: .seconds(delay))
        }
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        harness.crediting.calls.resolve(.failure(.network))
        #expect(await notice == .unconfirmed)
        #expect(harness.crediting.calls.callCount == 3)

        // 복귀 재전송이 다시 한도까지 실패해도 실패를 더하지 않습니다.
        async let failedAgain: Void = harness.purchases.resendUnfinished()
        for delay in [1, 2] {
            #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
            harness.crediting.calls.resolve(.failure(.network))
            #expect(await waitUntil { harness.clock.pendingSleepCount == 1 })
            harness.clock.advance(by: .seconds(delay))
        }
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        harness.crediting.calls.resolve(.failure(.network))
        await failedAgain

        async let resent: Void = harness.purchases.resendUnfinished()
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        harness.crediting.calls.resolve(.success(()))
        await resent
        #expect(
            harness.analytics.events == [
                Expected.requested("p2"),
                Expected.failed("p2", reason: "unconfirmed"),
                Expected.succeeded("p2", source: "resend"),
            ]
        )
    }

    @Test("구매 탭의 적립에 복귀 재전송이 합류해도 구매 완료는 결제 흐름으로 한 번이다")
    func joinedResendCountsOnce() async throws {
        let harness = PurchaseHarness()
        let transaction = harness.transaction(4, product: "p1")
        _ = await pay(harness, "p1", result: .purchased(transaction))
        harness.billing.unfinished = [transaction]
        async let notice = harness.purchases.creditPurchase(transaction)
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        async let resent: Void = harness.purchases.resendUnfinished()
        try await Task.sleep(for: .milliseconds(50))
        harness.crediting.calls.resolve(.success(()))
        _ = await notice
        await resent
        await harness.purchases.resendUnfinished()
        #expect(harness.analytics.events == [Expected.requested("p1"), Expected.succeeded("p1", source: "purchase")])
    }

    @Test("복귀 재전송이 먼저 보낸 거래도 결제 흐름에서 받은 거래면 결제 흐름의 구매 완료다")
    func resendStartedFirstStillCountsAsPurchase() async throws {
        let harness = PurchaseHarness()
        let transaction = harness.transaction(5, product: "p1")
        harness.billing.unfinished = [transaction]
        async let resent: Void = harness.purchases.resendUnfinished()
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        _ = await pay(harness, "p1", result: .purchased(transaction))
        async let notice = harness.purchases.creditPurchase(transaction)
        try await Task.sleep(for: .milliseconds(50))
        harness.crediting.calls.resolve(.success(()))
        await resent
        _ = await notice
        #expect(harness.crediting.calls.callCount == 1)
        #expect(harness.analytics.events == [Expected.requested("p1"), Expected.succeeded("p1", source: "purchase")])
    }

    @Test("승인 뒤 거래 갱신으로 적립된 거래는 재전송의 구매 완료다")
    func approvedUpdateIsResend() async throws {
        let harness = PurchaseHarness()
        _ = await pay(harness, "p1", result: .pending)
        let observing = Task { await harness.purchases.observeTransactionUpdates() }
        defer { observing.cancel() }
        #expect(await waitUntil { harness.billing.isObservingUpdates })
        harness.billing.sendUpdate(harness.transaction(6, product: "p1"))
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        harness.crediting.calls.resolve(.success(()))
        #expect(await waitUntil { harness.analytics.events.count == 3 })
        #expect(
            harness.analytics.events == [
                Expected.requested("p1"),
                Expected.failed("p1", reason: "pending"),
                Expected.succeeded("p1", source: "resend"),
            ]
        )
    }

    @Test("다른 회원의 거래는 보내지 않고 이벤트도 보내지 않으며, 적립 대기 중 회원이 바뀌어도 실패를 보내지 않는다")
    func otherMemberSendsNothing() async throws {
        let harness = PurchaseHarness()
        harness.billing.unfinished = [harness.transaction(7, token: UUID())]
        await harness.purchases.resendUnfinished()
        #expect(harness.analytics.events.isEmpty)

        let first = try #require(harness.member)
        let transaction = harness.transaction(8, product: "p2")
        _ = await pay(harness, "p2", result: .purchased(transaction))
        async let notice = harness.purchases.creditPurchase(transaction)
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        harness.crediting.calls.resolve(.failure(PurchaseHarness.badGateway))
        #expect(await waitUntil { harness.clock.pendingSleepCount == 1 })
        harness.member = UUID()
        harness.clock.advance(by: .seconds(1))
        #expect(await notice == .unconfirmed)
        #expect(harness.analytics.events == [Expected.requested("p2")])

        // 원래 회원이 돌아와 재전송으로 적립되면 결제 흐름이 아니라 재전송으로 셉니다.
        harness.member = first
        harness.billing.unfinished = [transaction]
        async let resent: Void = harness.purchases.resendUnfinished()
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        harness.crediting.calls.resolve(.success(()))
        await resent
        #expect(harness.analytics.events == [Expected.requested("p2"), Expected.succeeded("p2", source: "resend")])
    }

    @Test("요청하는 사이 로그아웃하거나 회원이 바뀌면 그 결과가 실패든 200이든 끝 이벤트를 보내지 않는다")
    func memberChangesWhileRequesting() async throws {
        let harness = PurchaseHarness()
        let first = try #require(harness.member)
        let loggedOut = harness.transaction(10, product: "p1")
        _ = await pay(harness, "p1", result: .purchased(loggedOut))
        async let unauthorized = harness.purchases.creditPurchase(loggedOut)
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        harness.member = nil
        harness.crediting.calls.resolve(.failure(.unauthorized))
        #expect(await unauthorized == .unconfirmed)

        harness.member = first
        let switched = harness.transaction(11, product: "p2")
        _ = await pay(harness, "p2", result: .purchased(switched))
        async let credited = harness.purchases.creditPurchase(switched)
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        harness.member = UUID()
        harness.crediting.calls.resolve(.success(()))
        _ = await credited
        #expect(harness.billing.finished == [11])
        #expect(harness.analytics.events == [Expected.requested("p1"), Expected.requested("p2")])
    }

    @Test("구매 탭을 떠난 뒤 끝난 첫 적립도 결제 흐름의 구매 완료다")
    func purchaseTabLeft() async throws {
        let harness = PurchaseHarness()
        let transaction = harness.transaction(12, product: "p3")
        _ = await pay(harness, "p3", result: .purchased(transaction))
        let screen = Task { await harness.purchases.creditPurchase(transaction) }
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        screen.cancel()
        harness.crediting.calls.resolve(.success(()))
        #expect(await screen.value == nil)
        #expect(harness.analytics.events == [Expected.requested("p3"), Expected.succeeded("p3", source: "purchase")])
    }

    @Test("구매 이벤트는 상품 ID와 정한 값만 싣고 거래 ID, 서명, 계정 토큰과 가격을 싣지 않는다")
    func carriesOnlyProductID() async throws {
        let harness = PurchaseHarness()
        let transaction = harness.transaction(9, product: "p2")
        _ = await pay(harness, "p2", result: .purchased(transaction))
        async let notice = harness.purchases.creditPurchase(transaction)
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        harness.crediting.calls.resolve(.success(()))
        _ = await notice
        let keys = Set(harness.analytics.events.flatMap(\.properties.keys))
        #expect(keys == ["product_id", "source"])
    }
}
