import Foundation
import ManyakAnalytics
import ManyakCommon
import ManyakCredit
import StoreKitTest
import Synchronization
import Testing

/// 실제 StoreKit 2 구현을 로컬 StoreKit 구성 파일의 상품과 거래로 돌립니다. 서버 적립은 대역으로 바꿔 서버에 요청하지 않습니다.
///
/// StoreKitTest는 앱 번들을 호스트로 둔 테스트에서만 상품을 읽어서 패키지 테스트가 아니라 이 타깃에 둡니다.
/// 결제 시트는 띄우지 않고, 테스트 세션은 거래 기록을 시뮬레이터 전체와 나누므로 차례로 돌립니다.
/// 테스트 구성이 등록되기 전에 시작한 프로세스에서는 결제가 실제 App Store 로그인 창에서 멈추므로
/// `scripts/test-app.sh`가 `StoreKitTestSetup`을 먼저 따로 돌립니다. 그래도 멈추면 시간 제한으로 검증을 끝냅니다.
@MainActor
@Suite("StoreKit 결제 구현", .serialized, .timeLimit(.minutes(1)))
struct StoreKitBillingTests {
    private static let productIDs = ["if_2000", "if_5000", "if_10000", "if_30000", "if_50000", "if_100000"]

    private let session: SKTestSession
    private let billing = StoreKitBilling()

    init() throws {
        session = try SKTestSession(contentsOf: StoreKitTestConfiguration.url)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
    }

    @Test("여섯 상품의 App Store 표시 가격을 읽는다")
    func displayPrices() async throws {
        let prices = try #require(await billing.displayPrices(for: Self.productIDs))
        #expect(Set(prices.keys) == Set(Self.productIDs))
        #expect(prices.values.allSatisfy { !$0.isEmpty })
        #expect(prices["if_2000"]?.contains("2,800") == true)
    }

    @Test("결제에 넣은 appAccountToken이 거래에 남고, 서명된 거래는 종료할 때까지 미종료 거래로 남는다")
    func purchaseKeepsTokenUntilFinished() async throws {
        let token = UUID()
        guard case .purchased(let transaction) = await billing.purchase(productID: "if_5000", appAccountToken: token)
        else {
            Issue.record("결제가 끝나지 않았습니다")
            return
        }
        #expect(transaction.productID == "if_5000")
        #expect(transaction.appAccountToken == token)
        #expect(transaction.signedTransaction.split(separator: ".").count == 3)
        #expect(await billing.unfinishedTransactions().map(\.id).contains(transaction.id))

        await billing.finish(transaction)
        #expect(await !billing.unfinishedTransactions().map(\.id).contains(transaction.id))
    }

    // 사용자의 결제 시트 취소는 테스트 세션이 만들지 못해 Store 단위 테스트의 대역으로 봅니다.
    @Test("결제 실패와 없는 상품은 실패로 돌려준다")
    func failed() async throws {
        session.failTransactionsEnabled = true
        session.failureError = .unknown
        #expect(await billing.purchase(productID: "if_2000", appAccountToken: UUID()) == .failed)

        session.failTransactionsEnabled = false
        #expect(await billing.purchase(productID: "if_unknown", appAccountToken: UUID()) == .failed)
    }

    @Test("구매 요청 승인 대기는 대기로 돌려주고, 승인되면 거래 갱신으로 같은 계정 토큰의 거래가 온다")
    func askToBuyArrivesAsUpdate() async throws {
        session.askToBuyEnabled = true
        let updates = billing.transactionUpdates()
        let token = UUID()
        #expect(await billing.purchase(productID: "if_10000", appAccountToken: token) == .pending)

        let pending = try #require(session.allTransactions().first { $0.productIdentifier == "if_10000" })
        try session.approveAskToBuyTransaction(identifier: pending.identifier)
        var iterator = updates.makeAsyncIterator()
        let approved = try #require(await iterator.next())
        #expect(approved.productID == "if_10000")
        #expect(approved.appAccountToken == token)
        await billing.finish(approved)
    }

    @Test("서버가 400으로 거절한 거래는 미종료로 남고, 다음 재전송에서 200을 받은 뒤에만 종료한다")
    func finishesOnlyAfterServerAccepts() async throws {
        let member = UUID()
        let crediting = ScriptedCrediting()
        let analytics = TrackedEvents()
        let restartedAnalytics = TrackedEvents()
        let purchases = CreditPurchases(
            billing: billing,
            products: FixedProducts(),
            crediting: crediting,
            members: StaticMembers(),
            accountToken: { member },
            analytics: analytics,
            clock: SystemClock(),
            retryDelays: [],
            announce: { _ in }
        )
        guard case .purchased(let transaction) = await purchases.pay(productID: "if_2000") else {
            Issue.record("결제가 끝나지 않았습니다")
            return
        }
        #expect(transaction.appAccountToken == member)

        crediting.next = .failure(.server(status: 400, code: "BAD_REQUEST", requestId: nil))
        #expect(await purchases.credit(transaction) == .rejected)
        #expect(await billing.unfinishedTransactions().map(\.id).contains(transaction.id))
        #expect(
            analytics.names == ["client_creditCharge_purchase_requested", "client_creditCharge_purchase_requested_failed"]
        )
        #expect(analytics.events.last?.properties == ["product_id": "if_2000", "reason": "rejected"])

        // 같은 실행에서는 거절을 기억하므로 새 객체로 앱을 다시 시작한 것처럼 보냅니다.
        let restarted = CreditPurchases(
            billing: billing,
            products: FixedProducts(),
            crediting: crediting,
            members: StaticMembers(),
            accountToken: { member },
            analytics: restartedAnalytics,
            clock: SystemClock(),
            retryDelays: [],
            announce: { _ in }
        )
        crediting.next = .success(())
        await restarted.resendUnfinished()
        #expect(await !billing.unfinishedTransactions().map(\.id).contains(transaction.id))
        // 미종료 거래에서 다시 읽은 서명 문자열은 서명 시각이 달라질 수 있어 같은 거래를 두 번 보냈는지만 봅니다.
        #expect(crediting.bodies.count == 2)
        #expect(
            restartedAnalytics.events == [
                AnalyticsEvent(
                    "client_creditCharge_purchase_requested_succeeded",
                    ["product_id": "if_2000", "source": "resend"]
                )
            ]
        )
    }
}

/// 보낸 분석 이벤트를 차례로 남기는 대역입니다. 실제 Amplitude로 보내지 않습니다.
private final class TrackedEvents: AnalyticsTracking {
    private let tracked = Mutex<[AnalyticsEvent]>([])

    var events: [AnalyticsEvent] {
        tracked.withLock { $0 }
    }

    var names: [String] {
        events.map(\.name)
    }

    func track(_ event: AnalyticsEvent) {
        tracked.withLock { $0.append(event) }
    }
}

/// 정한 결과를 돌려주고 받은 본문을 남기는 적립 대역입니다.
private final class ScriptedCrediting: AppStorePurchaseCrediting {
    private struct Record {
        var next: DomainResult<Void> = .success(())
        var bodies: [String] = []
    }

    private let record = Mutex(Record())

    var next: DomainResult<Void> {
        get { record.withLock { $0.next } }
        set { record.withLock { $0.next = newValue } }
    }

    var bodies: [String] {
        record.withLock { $0.bodies }
    }

    func creditAppStorePurchase(signedTransaction: String) async throws(CancellationError) -> DomainResult<Void> {
        record.withLock { record in
            record.bodies.append(signedTransaction)
            return record.next
        }
    }
}

private struct FixedProducts: CreditProductReader {
    func products() async throws(CancellationError) -> DomainResult<[CreditProduct]> {
        .success([CreditProduct(id: "if_2000", baseCredits: 2_000, bonusCredits: 0, totalCredits: 2_000)])
    }
}

@MainActor
@Observable
private final class StaticMembers: MemberCreditAccess {
    var memberCredit: MemberCredit? = MemberCredit(balance: 0, attendedToday: true)

    func refreshMemberCredit() async throws(CancellationError) -> DomainResult<MemberCredit> {
        .success(MemberCredit(balance: 2_000, attendedToday: true))
    }
}
