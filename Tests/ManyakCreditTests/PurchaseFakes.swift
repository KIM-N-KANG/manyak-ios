import Foundation
import ManyakCommon
import ManyakTesting
import Synchronization

@testable import ManyakCredit

/// App Store 대역입니다. 결제 결과는 `purchases.resolve(_:)`로 주고, 종료한 거래와 결제에 넣은 계정 토큰을 남깁니다.
final class FakeBilling: AppStoreBilling {
    private struct Record {
        var prices: [String: String]? = FakeBilling.allPrices
        var unfinished: [AppStoreTransaction] = []
        var finished: [UInt64] = []
        var tokens: [UUID] = []
        var updates: AsyncStream<AppStoreTransaction>.Continuation?
    }

    static let allPrices = ["p1": "₩2,800", "p2": "₩6,700", "p3": "₩13,200"]

    /// `.purchased`는 결과로 받은 거래를 그대로 돌려줍니다. 나머지 결과는 `PurchaseOutcome`으로 줍니다.
    let purchases = PendingCalls<AppStorePurchaseResult>()
    private let record = Mutex(Record())

    var prices: [String: String]? {
        get { record.withLock { $0.prices } }
        set { record.withLock { $0.prices = newValue } }
    }

    var unfinished: [AppStoreTransaction] {
        get { record.withLock { $0.unfinished } }
        set { record.withLock { $0.unfinished = newValue } }
    }

    var finished: [UInt64] {
        record.withLock { $0.finished }
    }

    var tokens: [UUID] {
        record.withLock { $0.tokens }
    }

    func displayPrices(for productIDs: [String]) async -> [String: String]? {
        prices
    }

    func purchase(productID: String, appAccountToken: UUID) async -> AppStorePurchaseResult {
        record.withLock { $0.tokens.append(appAccountToken) }
        switch try? await purchases.call() {
        case .success(let result)?: return result
        default: return .failed
        }
    }

    func unfinishedTransactions() async -> [AppStoreTransaction] {
        unfinished
    }

    func transactionUpdates() -> AsyncStream<AppStoreTransaction> {
        let (stream, continuation) = AsyncStream<AppStoreTransaction>.makeStream()
        record.withLock { $0.updates = continuation }
        return stream
    }

    /// 앱 밖이나 승인 뒤에 생긴 거래를 갱신으로 보냅니다.
    func sendUpdate(_ transaction: AppStoreTransaction) {
        _ = record.withLock { $0.updates }?.yield(transaction)
    }

    var isObservingUpdates: Bool {
        record.withLock { $0.updates != nil }
    }

    func finish(_ transaction: AppStoreTransaction) async {
        record.withLock { record in
            record.finished.append(transaction.id)
            record.unfinished.removeAll { $0.id == transaction.id }
        }
    }
}

/// 서버 상품 목록 대역입니다.
final class FakeProducts: CreditProductReader {
    let calls = PendingCalls<[CreditProduct]>()
    private let immediate = Mutex<DomainResult<[CreditProduct]>?>(.success(.sample))

    /// 값이 있으면 기다리지 않고 바로 돌려줍니다. `nil`이면 `calls.resolve(_:)`를 기다립니다.
    var immediateResult: DomainResult<[CreditProduct]>? {
        get { immediate.withLock { $0 } }
        set { immediate.withLock { $0 = newValue } }
    }

    func products() async throws(CancellationError) -> DomainResult<[CreditProduct]> {
        if let result = immediateResult { return result }
        return try await calls.call()
    }
}

/// 적립 요청 대역입니다. 보낸 본문을 차례로 남기고 결과는 `calls.resolve(_:)`로 줍니다.
final class FakeCrediting: AppStorePurchaseCrediting {
    let calls = PendingCalls<Void>()
    private let received = Mutex<[String]>([])

    var bodies: [String] {
        received.withLock { $0 }
    }

    func creditAppStorePurchase(signedTransaction: String) async throws(CancellationError) -> DomainResult<Void> {
        received.withLock { $0.append(signedTransaction) }
        return try await calls.call()
    }
}

/// 다시 읽기를 바로 끝내는 회원 잔액 대역입니다. 다시 읽은 횟수만 셉니다.
@MainActor
@Observable
final class CountingMembers: MemberCreditAccess {
    var memberCredit: MemberCredit? = MemberCredit(balance: 100, attendedToday: true)
    private(set) var refreshCount = 0

    func refreshMemberCredit() async throws(CancellationError) -> DomainResult<MemberCredit> {
        refreshCount += 1
        return .success(MemberCredit(balance: 5_100, attendedToday: true))
    }
}

/// 구매 객체와 대역 묶음입니다.
@MainActor
final class PurchaseHarness {
    let billing = FakeBilling()
    let products = FakeProducts()
    let crediting = FakeCrediting()
    let members = CountingMembers()
    let clock = ManualClock()
    var member: UUID? = UUID()
    let analytics = AnalyticsLog()
    private(set) var announced: [PurchaseNotice] = []
    private(set) lazy var purchases = CreditPurchases(
        billing: billing,
        products: products,
        crediting: crediting,
        members: members,
        accountToken: { [weak self] in self?.member },
        analytics: analytics,
        clock: clock,
        retryDelays: [.seconds(1), .seconds(2)],
        announce: { [weak self] in self?.announced.append($0) }
    )

    /// 지금 회원이 결제한 거래입니다.
    func transaction(_ id: UInt64, product: String = "p2", token: UUID? = nil) -> AppStoreTransaction {
        AppStoreTransaction(
            id: id,
            productID: product,
            appAccountToken: token ?? member,
            signedTransaction: "jws-\(id)"
        )
    }

    static let badRequest = DomainError.server(status: 400, code: "BAD_REQUEST", requestId: nil)
    static let badGateway = DomainError.server(status: 502, code: "BAD_GATEWAY", requestId: nil)
}

extension [CreditProduct] {
    /// 서버 순서입니다. `p3`는 App Store 가격이 없는 경우를 볼 때 가격에서 뺍니다.
    static let sample = [
        CreditProduct(id: "p1", baseCredits: 2_000, bonusCredits: 0, totalCredits: 2_000),
        CreditProduct(id: "p2", baseCredits: 4_800, bonusCredits: 200, totalCredits: 5_000),
        CreditProduct(id: "p3", baseCredits: 9_400, bonusCredits: 600, totalCredits: 10_000),
    ]
}
