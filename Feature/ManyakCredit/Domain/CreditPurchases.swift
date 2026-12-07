import Foundation
import ManyakAnalytics
import ManyakCommon

/// 이프 구매의 앱 수명 객체입니다. 구매 탭의 결제, 거래 갱신과 종료하지 않은 거래의 재전송이 모두 같은 적립 경로를 지납니다.
///
/// 거래는 서버가 200으로 받은 뒤에만 종료합니다. 400은 종료하지 않고 이 실행의 같은 회원에게 다시 보내지 않으며,
/// 5xx와 응답 유실은 같은 본문으로 간격을 늘려 다시 보냅니다. 한도까지 실패하면 거래가 남아 다음 시작과 복귀 때 다시 보냅니다.
/// 거래의 `appAccountToken`이 지금 회원과 다르면 보내지 않습니다. 서버가 400으로 거절할 거래라서 그 회원이 돌아올 때까지 둡니다.
///
/// 적립 완료는 거래 하나에 한 번만 알립니다. 구매 탭이 시작한 적립은 구매 탭이 알리고, 구매 탭을 떠났으면 앱 전체 안내로 알립니다.
///
/// 구매 분석 이벤트도 여기서 보냅니다. 재전송은 화면 없이 끝나므로 화면 Store가 결과를 모두 볼 수 없습니다.
/// 구매 완료는 적립 요청 한 번(재시도 포함)이 200으로 끝날 때 보내고, 200을 받은 거래는 다시 보내지 않으므로 거래당 한 번입니다.
/// 구매 실패는 구매 탭이 연 결제와 그 첫 적립 결과에만 보내 재전송이 실패할 때마다 늘지 않습니다.
@MainActor
public final class CreditPurchases {
    /// 서버 거절을 회원과 거래로 기억합니다. 다른 회원으로 바뀌면 다른 열쇠라 섞이지 않습니다.
    private struct RejectedKey: Hashable {
        let member: UUID
        let transactionID: UInt64
    }

    /// 진행 중인 적립 요청입니다. 구매 탭이 시작했으면 그 결과 안내도 구매 탭이 맡습니다.
    private struct Crediting {
        let task: Task<CreditingOutcome, Never>
        let startedByPurchaseTab: Bool
    }

    private let billing: any AppStoreBilling
    private let products: any CreditProductReader
    private let crediting: any AppStorePurchaseCrediting
    private let members: any MemberCreditAccess
    private let accountToken: @MainActor () -> UUID?
    private let analytics: any AnalyticsTracking
    private let clock: any AppClock
    private let retryDelays: [Duration]
    private let announce: @MainActor (PurchaseNotice) -> Void
    private var inFlight: [UInt64: Crediting] = [:]
    private var rejected: Set<RejectedKey> = []
    /// 이 실행에서 200을 받아 종료한 거래입니다. 미리 받아 둔 미종료 목록에 남아 있어도 다시 보내지 않습니다.
    private var credited: Set<UInt64> = []
    /// 적립 완료를 이미 알린 거래입니다.
    private var noticed: Set<UInt64> = []
    private var knownProducts: [String: CreditProduct] = [:]
    /// 이 실행에서 구매 탭이 연 결제로 받았고 첫 적립 결과를 아직 보내지 않은 거래입니다. 구매 완료의 `source`와 구매 실패를 가릅니다.
    private var purchaseFlow: Set<UInt64> = []

    /// - Parameters:
    ///   - accountToken: 지금 회원의 공개 식별자입니다. 회원이 아니거나 프로필을 아직 받지 못했으면 `nil`입니다.
    ///   - retryDelays: 5xx와 응답 유실 뒤 다시 보내기 전 기다리는 시간입니다. 개수가 재전송 횟수입니다.
    ///   - announce: 구매 탭이 결과를 받지 못하는 적립 완료(승인 대기 뒤 승인, 재전송, 구매 탭을 떠난 뒤 끝난 적립)의 안내입니다.
    public init(
        billing: any AppStoreBilling,
        products: any CreditProductReader,
        crediting: any AppStorePurchaseCrediting,
        members: any MemberCreditAccess,
        accountToken: @escaping @MainActor () -> UUID?,
        analytics: any AnalyticsTracking,
        clock: any AppClock,
        retryDelays: [Duration] = [.seconds(1), .seconds(2), .seconds(4), .seconds(8), .seconds(16)],
        announce: @escaping @MainActor (PurchaseNotice) -> Void
    ) {
        self.billing = billing
        self.products = products
        self.crediting = crediting
        self.members = members
        self.accountToken = accountToken
        self.analytics = analytics
        self.clock = clock
        self.retryDelays = retryDelays
        self.announce = announce
    }

    /// 구매 탭의 상품입니다. 서버 순서를 따르고 App Store 가격이 없는 상품은 빼며 고정 가격으로 채우지 않습니다.
    public func offers() async throws(CancellationError) -> CreditOfferList {
        guard case .success(let items) = try await products.products() else { return .failed }
        remember(items)
        guard let prices = await billing.displayPrices(for: items.map(\.id)) else { return .failed }
        if Task.isCancelled { throw CancellationError() }
        let offers = items.compactMap { item in prices[item.id].map { CreditOffer(product: item, displayPrice: $0) } }
        return offers.isEmpty ? .failed : .loaded(offers)
    }

    /// 결제 시트를 띄웁니다. 회원 공개 식별자를 모르면 시작하지 않고 구매 시작도 보내지 않습니다.
    public func pay(productID: String) async -> AppStorePurchaseResult {
        guard let token = accountToken() else { return .failed }
        analytics.track(.creditChargePurchaseRequested(productID: productID))
        let result = await billing.purchase(productID: productID, appAccountToken: token)
        let failure: PurchaseFailureReason
        switch result {
        case .purchased(let transaction):
            purchaseFlow.insert(transaction.id)
            return result
        case .cancelled: failure = .canceled
        case .pending: failure = .pending
        case .failed: failure = .storeError
        }
        analytics.track(.creditChargePurchaseFailed(productID: productID, reason: failure))
        return result
    }

    /// 구매 탭에서 결제를 마친 거래를 적립하고, 구매 탭이 띄울 결과 안내를 돌려줍니다.
    ///
    /// 요청은 부른 쪽과 따로 도는 앱 수명 작업이라 구매 탭을 떠나도 끝까지 보냅니다. 그사이 부른 작업이 취소됐으면(구매 탭을 떠남)
    /// 적립 완료를 앱 전체 안내로 알리고 `nil`을 돌려줍니다. 같은 적립을 다른 경로가 이미 알렸어도 `nil`입니다.
    /// 거절과 미확인은 구매 탭을 떠났으면 알리지 않습니다. 화면 밖의 다른 경로와 같습니다.
    public func creditPurchase(_ transaction: AppStoreTransaction) async -> PurchaseNotice? {
        let notice: PurchaseNotice
        let outcome = await credit(transaction, fromPurchaseTab: true).outcome
        // 보내지 않고 끝났으면(다른 회원) 결제 흐름 표시를 지워 그 회원이 돌아와 재전송으로 적립될 때 `resend`로 셉니다.
        purchaseFlow.remove(transaction.id)
        switch outcome {
        case .credited:
            guard let credited = await claimCreditedNotice(for: transaction) else { return nil }
            notice = credited
        case .rejected: notice = .rejected
        case .unconfirmed, .otherMember: notice = .unconfirmed
        }
        guard Task.isCancelled else { return notice }
        if case .credited = notice {
            announce(notice)
        }
        return nil
    }

    /// 거래 하나를 적립합니다. 결과를 알리지 않습니다.
    public func credit(_ transaction: AppStoreTransaction) async -> CreditingOutcome {
        await credit(transaction, fromPurchaseTab: false).outcome
    }

    /// 종료하지 않은 거래를 다시 보냅니다. 앱 시작(회원 식별자 도착), 로그인 회원 변경과 포그라운드 복귀 때 부릅니다.
    public func resendUnfinished() async {
        guard accountToken() != nil else { return }
        let transactions = await billing.unfinishedTransactions()
        await withTaskGroup(of: Void.self) { group in
            for transaction in transactions {
                group.addTask { await self.creditInBackground(transaction) }
            }
        }
    }

    /// 거래 갱신을 앱 수명 동안 받습니다. 승인 대기 뒤 승인된 거래와 앱 밖에서 생긴 거래가 여기로 들어옵니다.
    public func observeTransactionUpdates() async {
        for await transaction in billing.transactionUpdates() {
            Task { await self.creditInBackground(transaction) }
        }
    }

    /// 같은 거래가 이미 진행 중이면 새로 보내지 않고 그 결과를 함께 기다립니다. 이 실행에서 이미 적립한 거래는 보내지 않습니다.
    private func credit(
        _ transaction: AppStoreTransaction,
        fromPurchaseTab: Bool
    ) async -> (outcome: CreditingOutcome, joinedPurchaseTab: Bool) {
        guard let member = accountToken(), transaction.appAccountToken == member else { return (.otherMember, false) }
        if let running = inFlight[transaction.id] {
            return (await running.task.value, running.startedByPurchaseTab)
        }
        if credited.contains(transaction.id) { return (.credited, false) }
        if rejected.contains(RejectedKey(member: member, transactionID: transaction.id)) { return (.rejected, false) }
        let task = Task {
            let outcome = await self.submit(transaction, member: member)
            self.report(outcome, of: transaction, member: member)
            return outcome
        }
        inFlight[transaction.id] = Crediting(task: task, startedByPurchaseTab: fromPurchaseTab)
        let outcome = await task.value
        inFlight[transaction.id] = nil
        return (outcome, false)
    }

    /// 구매 탭 밖에서 끝난 적립은 앱 전체 안내로 알립니다. 거절과 미확인은 다음 기회에 다시 보내므로 알리지 않습니다.
    /// 구매 탭이 시작한 적립에 합류했으면 안내는 구매 탭이 맡습니다.
    private func creditInBackground(_ transaction: AppStoreTransaction) async {
        let (outcome, joinedPurchaseTab) = await credit(transaction, fromPurchaseTab: false)
        guard outcome == .credited, !joinedPurchaseTab,
            let notice = await claimCreditedNotice(for: transaction)
        else { return }
        announce(notice)
    }

    /// 적립 완료 안내를 이 거래에 한 번만 내도록 차지합니다. 이미 알렸으면 `nil`입니다.
    private func claimCreditedNotice(for transaction: AppStoreTransaction) async -> PurchaseNotice? {
        guard noticed.insert(transaction.id).inserted else { return nil }
        return .credited(totalCredits: await totalCredits(of: transaction.productID))
    }

    /// 적립 완료 안내의 총량입니다. 구매 탭을 연 적이 없으면 상품 목록을 한 번 읽고, 그래도 모르면 `nil`입니다.
    func totalCredits(of productID: String) async -> Int? {
        if knownProducts[productID] == nil, case .success(let items)? = try? await products.products() {
            remember(items)
        }
        return knownProducts[productID]?.totalCredits
    }

    /// 적립 요청 한 번의 결과를 분석 이벤트로 보냅니다. 함께 기다린 호출이 여럿이어도 요청마다 한 번만 부릅니다.
    /// 요청하는 사이 회원이 바뀌었거나 로그아웃했으면 보내지 않습니다. 그 회원의 결과가 지금 회원에게 붙기 때문입니다.
    private func report(_ outcome: CreditingOutcome, of transaction: AppStoreTransaction, member: UUID) {
        let fromPurchaseTab = purchaseFlow.remove(transaction.id) != nil
        guard accountToken() == member else { return }
        let productID = transaction.productID
        switch outcome {
        case .credited:
            let source: PurchaseCreditSource = fromPurchaseTab ? .purchase : .resend
            analytics.track(.creditChargePurchaseSucceeded(productID: productID, source: source))
        case .rejected where fromPurchaseTab:
            analytics.track(.creditChargePurchaseFailed(productID: productID, reason: .rejected))
        case .unconfirmed where fromPurchaseTab:
            analytics.track(.creditChargePurchaseFailed(productID: productID, reason: .unconfirmed))
        case .rejected, .unconfirmed, .otherMember:
            break
        }
    }

    private func remember(_ items: [CreditProduct]) {
        for item in items {
            knownProducts[item.id] = item
        }
    }

    private func submit(_ transaction: AppStoreTransaction, member: UUID) async -> CreditingOutcome {
        var delays = retryDelays[...]
        while true {
            let result: DomainResult<Void>
            do {
                result = try await crediting.creditAppStorePurchase(signedTransaction: transaction.signedTransaction)
            } catch {
                return .unconfirmed
            }
            switch result {
            case .success:
                await billing.finish(transaction)
                credited.insert(transaction.id)
                // 응답 잔액을 더하지 않고 회원 정보를 다시 읽습니다. 안내는 다시 읽기를 기다리지 않습니다.
                let members = members
                Task { _ = try? await members.refreshMemberCredit() }
                return .credited
            case .failure(.server(status: 400, _, _)):
                // 요청 사이 회원이 바뀌었으면 다른 회원의 인증으로 받은 거절이라 원래 회원에게는 기억하지 않습니다.
                guard accountToken() == member else { return .otherMember }
                rejected.insert(RejectedKey(member: member, transactionID: transaction.id))
                return .rejected
            case .failure(let error) where Self.isRetryable(error):
                guard let delay = delays.popFirst() else { return .unconfirmed }
                do {
                    try await clock.sleep(for: delay)
                } catch {
                    return .unconfirmed
                }
                // 기다리는 사이 회원이 바뀌었으면 다른 회원의 인증으로 보내지 않고 그 회원이 돌아올 때까지 둡니다.
                guard accountToken() == member else { return .otherMember }
            case .failure:
                return .unconfirmed
            }
        }
    }

    /// 응답 유실과 서버 오류입니다. 서버는 같은 거래의 본인 재요청을 적립 없이 같은 주문으로 받습니다.
    private static func isRetryable(_ error: DomainError) -> Bool {
        switch error {
        case .network: true
        case .server(let status, _, _): status >= 500
        default: false
        }
    }
}
