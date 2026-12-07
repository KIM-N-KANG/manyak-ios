import Foundation
import ManyakCommon
import ManyakTesting
import Testing

@testable import ManyakCredit

@MainActor
@Suite("App Store 구매 적립")
struct CreditPurchasesTests {
    @Test("결제에는 지금 회원의 공개 식별자를 appAccountToken으로 넣고, 회원을 모르면 결제를 시작하지 않는다")
    func appAccountToken() async throws {
        let harness = PurchaseHarness()
        let member = try #require(harness.member)
        async let paid = harness.purchases.pay(productID: "p2")
        #expect(await waitUntil { harness.billing.purchases.waitingCount == 1 })
        harness.billing.purchases.resolve(.success(.cancelled))
        #expect(await paid == .cancelled)
        #expect(harness.billing.tokens == [member])

        harness.member = nil
        #expect(await harness.purchases.pay(productID: "p2") == .failed)
        #expect(harness.billing.tokens == [member])
    }

    @Test("서버가 200으로 받은 뒤에만 거래를 종료하고 회원 정보를 다시 읽는다")
    func finishesOnlyAfterSuccess() async throws {
        let harness = PurchaseHarness()
        let transaction = harness.transaction(1)
        async let outcome = harness.purchases.credit(transaction)
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        #expect(harness.billing.finished.isEmpty)
        harness.crediting.calls.resolve(.success(()))
        #expect(await outcome == .credited)
        #expect(harness.billing.finished == [1])
        #expect(harness.crediting.bodies == ["jws-1"])
        #expect(await waitUntil { harness.members.refreshCount == 1 })
    }

    @Test("400을 받은 거래는 종료하지 않고 같은 실행의 같은 회원에게 다시 보내지 않는다")
    func rejectedIsNotFinished() async throws {
        let harness = PurchaseHarness()
        let transaction = harness.transaction(1)
        async let outcome = harness.purchases.credit(transaction)
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        harness.crediting.calls.resolve(.failure(PurchaseHarness.badRequest))
        #expect(await outcome == .rejected)
        #expect(harness.billing.finished.isEmpty)

        harness.billing.unfinished = [transaction]
        await harness.purchases.resendUnfinished()
        #expect(await harness.purchases.credit(transaction) == .rejected)
        #expect(harness.crediting.calls.callCount == 1)
        #expect(harness.billing.finished.isEmpty)
    }

    @Test("5xx와 응답 유실은 같은 본문으로 간격을 두고 다시 보내고, 성공하면 그때 종료한다")
    func retriesServerErrorsAndLostResponses() async throws {
        let harness = PurchaseHarness()
        async let outcome = harness.purchases.credit(harness.transaction(7))
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        harness.crediting.calls.resolve(.failure(PurchaseHarness.badGateway))
        #expect(await waitUntil { harness.clock.pendingSleepCount == 1 })
        #expect(harness.crediting.calls.callCount == 1)
        harness.clock.advance(by: .seconds(1))
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        harness.crediting.calls.resolve(.failure(.network))
        #expect(await waitUntil { harness.clock.pendingSleepCount == 1 })
        harness.clock.advance(by: .seconds(2))
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        #expect(harness.billing.finished.isEmpty)
        harness.crediting.calls.resolve(.success(()))
        #expect(await outcome == .credited)
        #expect(harness.crediting.bodies == ["jws-7", "jws-7", "jws-7"])
        #expect(harness.billing.finished == [7])
    }

    @Test("재전송 한도까지 실패하면 거래를 종료하지 않고 남겨 다음 복귀 때 다시 보낸다")
    func unconfirmedStaysUnfinished() async throws {
        let harness = PurchaseHarness()
        let transaction = harness.transaction(3)
        harness.billing.unfinished = [transaction]
        async let outcome = harness.purchases.credit(transaction)
        for delay in [1, 2] {
            #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
            harness.crediting.calls.resolve(.failure(.network))
            #expect(await waitUntil { harness.clock.pendingSleepCount == 1 })
            harness.clock.advance(by: .seconds(delay))
        }
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        harness.crediting.calls.resolve(.failure(.network))
        #expect(await outcome == .unconfirmed)
        #expect(harness.billing.finished.isEmpty)
        #expect(harness.billing.unfinished == [transaction])

        // 다음 복귀에서 같은 본문을 다시 보내고 이번에는 받습니다.
        async let resent: Void = harness.purchases.resendUnfinished()
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        harness.crediting.calls.resolve(.success(()))
        await resent
        #expect(harness.billing.finished == [3])
        #expect(harness.crediting.bodies == Array(repeating: "jws-3", count: 4))
    }

    @Test("시작과 복귀의 재전송은 지금 회원의 거래만 보내고 다른 회원과 계정 토큰 없는 거래는 남긴다")
    func resendsOnlyCurrentMember() async throws {
        let harness = PurchaseHarness()
        let mine = harness.transaction(1)
        let other = harness.transaction(2, token: UUID())
        let unknown = AppStoreTransaction(id: 3, productID: "p1", appAccountToken: nil, signedTransaction: "jws-3")
        harness.billing.unfinished = [mine, other, unknown]
        async let resent: Void = harness.purchases.resendUnfinished()
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        harness.crediting.calls.resolve(.success(()))
        await resent
        #expect(harness.crediting.bodies == ["jws-1"])
        #expect(harness.billing.unfinished == [other, unknown])
        // 화면 밖에서 끝난 적립은 상품의 적립 총량으로 알립니다.
        #expect(harness.announced == [.credited(totalCredits: 5_000)])
    }

    @Test("회원 식별자가 아직 없으면 재전송하지 않고, 다른 회원이 로그인하면 그 회원의 거래만 보낸다")
    func memberChange() async throws {
        let harness = PurchaseHarness()
        let first = try #require(harness.member)
        let firstPurchase = harness.transaction(1)
        harness.member = nil
        harness.billing.unfinished = [firstPurchase]
        await harness.purchases.resendUnfinished()
        #expect(harness.crediting.calls.callCount == 0)

        harness.member = UUID()
        await harness.purchases.resendUnfinished()
        #expect(harness.crediting.calls.callCount == 0)
        #expect(await harness.purchases.credit(firstPurchase) == .otherMember)

        harness.member = first
        async let resent: Void = harness.purchases.resendUnfinished()
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        harness.crediting.calls.resolve(.success(()))
        await resent
        #expect(harness.billing.finished == [1])
    }

    @Test("구매 탭과 복귀 재전송이 같은 거래를 함께 보내도 요청은 하나고, 안내는 구매 탭 하나다")
    func sameTransactionOnce() async throws {
        let harness = PurchaseHarness()
        let transaction = harness.transaction(5)
        harness.billing.unfinished = [transaction]
        async let fromScreen = harness.purchases.creditPurchase(transaction)
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        async let resent: Void = harness.purchases.resendUnfinished()
        try await Task.sleep(for: .milliseconds(50))
        #expect(harness.crediting.calls.callCount == 1)
        harness.crediting.calls.resolve(.success(()))
        #expect(await fromScreen == .credited(totalCredits: 5_000))
        await resent
        #expect(harness.crediting.calls.callCount == 1)
        #expect(harness.billing.finished == [5])
        #expect(harness.announced.isEmpty)
    }

    @Test("구매 탭을 떠난 뒤 끝난 적립은 앱 전체 안내로 한 번 알린다")
    func purchaseTabLeftBeforeCredited() async throws {
        let harness = PurchaseHarness()
        let screen = Task { await harness.purchases.creditPurchase(harness.transaction(4)) }
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        screen.cancel()
        harness.crediting.calls.resolve(.success(()))
        #expect(await screen.value == nil)
        #expect(harness.billing.finished == [4])
        #expect(harness.announced == [.credited(totalCredits: 5_000)])
    }

    @Test("이 실행에서 적립을 마친 거래는 미리 받아 둔 미종료 목록에 있어도 다시 보내거나 알리지 않는다")
    func creditedTransactionIsNotResent() async throws {
        let harness = PurchaseHarness()
        let transaction = harness.transaction(6)
        async let fromScreen = harness.purchases.creditPurchase(transaction)
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        harness.crediting.calls.resolve(.success(()))
        #expect(await fromScreen == .credited(totalCredits: 5_000))

        harness.billing.unfinished = [transaction]
        await harness.purchases.resendUnfinished()
        #expect(harness.crediting.calls.callCount == 1)
        #expect(harness.announced.isEmpty)
    }

    @Test("상품 목록을 읽지 못하면 수량 없이 적립 완료를 알린다")
    func creditedWithoutKnownAmount() async throws {
        let harness = PurchaseHarness()
        harness.products.immediateResult = .failure(.network)
        harness.billing.unfinished = [harness.transaction(8)]
        async let resent: Void = harness.purchases.resendUnfinished()
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        harness.crediting.calls.resolve(.success(()))
        await resent
        #expect(harness.announced == [.credited(totalCredits: nil)])
    }

    @Test("재전송을 기다리는 사이 회원이 바뀌면 보내지 않고, 원래 회원이 돌아오면 다시 보낸다")
    func memberChangesDuringRetry() async throws {
        let harness = PurchaseHarness()
        let first = try #require(harness.member)
        let transaction = harness.transaction(10)
        async let outcome = harness.purchases.credit(transaction)
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        harness.crediting.calls.resolve(.failure(PurchaseHarness.badGateway))
        #expect(await waitUntil { harness.clock.pendingSleepCount == 1 })
        harness.member = UUID()
        harness.clock.advance(by: .seconds(1))
        #expect(await outcome == .otherMember)
        #expect(harness.crediting.calls.callCount == 1)

        harness.member = first
        async let again = harness.purchases.credit(transaction)
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        harness.crediting.calls.resolve(.success(()))
        #expect(await again == .credited)
    }

    @Test("승인 대기 뒤 거래 갱신으로 들어온 거래도 같은 경로로 적립하고 알린다")
    func transactionUpdates() async throws {
        let harness = PurchaseHarness()
        let observing = Task { await harness.purchases.observeTransactionUpdates() }
        defer { observing.cancel() }
        #expect(await waitUntil { harness.billing.isObservingUpdates })
        harness.billing.sendUpdate(harness.transaction(9, product: "p1"))
        #expect(await waitUntil { harness.crediting.calls.waitingCount == 1 })
        harness.crediting.calls.resolve(.success(()))
        #expect(await waitUntil { harness.announced == [.credited(totalCredits: 2_000)] })
        #expect(harness.billing.finished == [9])
    }

    @Test("상품은 서버 순서를 따르고 App Store 가격이 없는 상품은 빼며, 어느 쪽이든 실패하면 실패다")
    func offers() async throws {
        let harness = PurchaseHarness()
        harness.billing.prices = ["p2": "₩6,700", "p1": "₩2,800"]
        let offers = try await harness.purchases.offers()
        #expect(
            offers
                == .loaded([
                    CreditOffer(product: [CreditProduct].sample[0], displayPrice: "₩2,800"),
                    CreditOffer(product: [CreditProduct].sample[1], displayPrice: "₩6,700"),
                ])
        )

        harness.billing.prices = nil
        #expect(try await harness.purchases.offers() == .failed)
        harness.billing.prices = FakeBilling.allPrices
        harness.products.immediateResult = .failure(.network)
        #expect(try await harness.purchases.offers() == .failed)
        harness.products.immediateResult = .success([])
        #expect(try await harness.purchases.offers() == .failed)
    }
}
