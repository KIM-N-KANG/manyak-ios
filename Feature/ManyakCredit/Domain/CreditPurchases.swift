import Foundation
import ManyakCommon

/// 이프 구매의 앱 수명 객체입니다. 구매 탭의 결제, 거래 갱신과 종료하지 않은 거래의 재전송이 모두 같은 적립 경로를 지납니다.
///
/// 거래는 서버가 200으로 받은 뒤에만 종료합니다. 400은 종료하지 않고 이 실행의 같은 회원에게 다시 보내지 않으며,
/// 5xx와 응답 유실은 같은 본문으로 간격을 늘려 다시 보냅니다. 한도까지 실패하면 거래가 남아 다음 시작과 복귀 때 다시 보냅니다.
/// 거래의 `appAccountToken`이 지금 회원과 다르면 보내지 않습니다. 서버가 400으로 거절할 거래라서 그 회원이 돌아올 때까지 둡니다.
@MainActor
public final class CreditPurchases {
    /// 서버 거절을 회원과 거래로 기억합니다. 다른 회원으로 바뀌면 다른 열쇠라 섞이지 않습니다.
    private struct RejectedKey: Hashable {
        let member: UUID
        let transactionID: UInt64
    }

    private let billing: any AppStoreBilling
    private let products: any CreditProductReader
    private let crediting: any AppStorePurchaseCrediting
    private let members: any MemberCreditAccess
    private let accountToken: @MainActor () -> UUID?
    private let clock: any AppClock
    private let retryDelays: [Duration]
    private let announce: @MainActor (PurchaseNotice) -> Void
    private var inFlight: [UInt64: Task<CreditingOutcome, Never>] = [:]
    private var rejected: Set<RejectedKey> = []
    private var knownProducts: [String: CreditProduct] = [:]

    /// - Parameters:
    ///   - accountToken: 지금 회원의 공개 식별자입니다. 회원이 아니거나 프로필을 아직 받지 못했으면 `nil`입니다.
    ///   - retryDelays: 5xx와 응답 유실 뒤 다시 보내기 전 기다리는 시간입니다. 개수가 재전송 횟수입니다.
    ///   - announce: 구매 탭 밖에서 끝난 적립(승인 대기 뒤 승인, 재전송)의 안내입니다.
    public init(
        billing: any AppStoreBilling,
        products: any CreditProductReader,
        crediting: any AppStorePurchaseCrediting,
        members: any MemberCreditAccess,
        accountToken: @escaping @MainActor () -> UUID?,
        clock: any AppClock,
        retryDelays: [Duration] = [.seconds(1), .seconds(2), .seconds(4), .seconds(8), .seconds(16)],
        announce: @escaping @MainActor (PurchaseNotice) -> Void
    ) {
        self.billing = billing
        self.products = products
        self.crediting = crediting
        self.members = members
        self.accountToken = accountToken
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

    /// 결제 시트를 띄웁니다. 회원 공개 식별자를 모르면 시작하지 않습니다.
    public func pay(productID: String) async -> AppStorePurchaseResult {
        guard let token = accountToken() else { return .failed }
        return await billing.purchase(productID: productID, appAccountToken: token)
    }

    /// 거래 하나를 적립합니다. 같은 거래가 이미 진행 중이면 새로 보내지 않고 그 결과를 함께 기다립니다.
    ///
    /// 요청은 부른 쪽과 따로 도는 앱 수명 작업이라 구매 탭을 떠나도 끝까지 보냅니다.
    public func credit(_ transaction: AppStoreTransaction) async -> CreditingOutcome {
        guard let member = accountToken(), transaction.appAccountToken == member else { return .otherMember }
        if rejected.contains(RejectedKey(member: member, transactionID: transaction.id)) { return .rejected }
        if let running = inFlight[transaction.id] {
            return await running.value
        }
        let task = Task { await self.submit(transaction, member: member) }
        inFlight[transaction.id] = task
        let outcome = await task.value
        inFlight[transaction.id] = nil
        return outcome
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

    /// 구매 탭 밖에서 끝난 적립은 앱 전체 안내로 알립니다. 거절과 미확인은 다음 기회에 다시 보내므로 알리지 않습니다.
    private func creditInBackground(_ transaction: AppStoreTransaction) async {
        guard await credit(transaction) == .credited else { return }
        guard let totalCredits = await totalCredits(of: transaction.productID) else { return }
        announce(.credited(totalCredits: totalCredits))
    }

    /// 적립 완료 안내의 총량입니다. 구매 탭을 연 적이 없으면 상품 목록을 한 번 읽습니다.
    func totalCredits(of productID: String) async -> Int? {
        if knownProducts[productID] == nil, case .success(let items)? = try? await products.products() {
            remember(items)
        }
        return knownProducts[productID]?.totalCredits
    }

    private func remember(_ items: [CreditProduct]) {
        for item in items {
            knownProducts[item.id] = item
        }
    }

    private func submit(_ transaction: AppStoreTransaction, member: UUID) async -> CreditingOutcome {
        var delays = retryDelays[...]
        while true {
            let result: DomainResult<Int>
            do {
                result = try await crediting.creditAppStorePurchase(signedTransaction: transaction.signedTransaction)
            } catch {
                return .unconfirmed
            }
            switch result {
            case .success:
                await billing.finish(transaction)
                // 응답 잔액을 더하지 않고 회원 정보를 다시 읽습니다. 안내는 다시 읽기를 기다리지 않습니다.
                let members = members
                Task { _ = try? await members.refreshMemberCredit() }
                return .credited
            case .failure(.server(status: 400, _, _)):
                rejected.insert(RejectedKey(member: member, transactionID: transaction.id))
                return .rejected
            case .failure(let error) where Self.isRetryable(error):
                guard let delay = delays.popFirst() else { return .unconfirmed }
                do {
                    try await clock.sleep(for: delay)
                } catch {
                    return .unconfirmed
                }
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
