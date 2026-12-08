import Foundation
import StoreKit
import Synchronization

/// StoreKit 2를 부르는 유일한 구현입니다. StoreKit 타입은 이 파일 밖으로 나가지 않습니다.
///
/// 서명 검증은 서버가 합니다. 기기 검증에 실패한 거래도 서명된 문자열을 그대로 넘겨 서버가 판정하게 합니다.
public final class StoreKitBilling: AppStoreBilling {
    /// 넘겨준 거래를 종료할 때 다시 찾지 않도록 둡니다. 종료하면 지웁니다.
    private let handedOut = Mutex<[UInt64: Transaction]>([:])

    public init() {}

    public func displayPrices(for productIDs: [String]) async -> [String: String]? {
        do {
            let products = try await Product.products(for: productIDs)
            return Dictionary(products.map { ($0.id, $0.displayPrice) }, uniquingKeysWith: { first, _ in first })
        } catch {
            return nil
        }
    }

    public func purchase(productID: String, appAccountToken: UUID) async -> AppStorePurchaseResult {
        do {
            guard let product = try await Product.products(for: [productID]).first else { return .failed }
            switch try await product.purchase(options: [.appAccountToken(appAccountToken)]) {
            case .success(let verification):
                return .purchased(remember(verification))
            case .userCancelled:
                return .cancelled
            case .pending:
                return .pending
            @unknown default:
                return .failed
            }
        } catch StoreKitError.userCancelled {
            return .cancelled
        } catch {
            return .failed
        }
    }

    public func unfinishedTransactions() async -> [AppStoreTransaction] {
        var transactions: [AppStoreTransaction] = []
        for await verification in Transaction.unfinished where !Self.isRevoked(verification) {
            transactions.append(remember(verification))
        }
        return transactions
    }

    public func transactionUpdates() -> AsyncStream<AppStoreTransaction> {
        AsyncStream { continuation in
            let task = Task {
                for await verification in Transaction.updates where !Self.isRevoked(verification) {
                    continuation.yield(self.remember(verification))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func finish(_ transaction: AppStoreTransaction) async {
        if let stored = handedOut.withLock({ $0.removeValue(forKey: transaction.id) }) {
            await stored.finish()
            return
        }
        for await verification in Transaction.unfinished where verification.unsafePayloadValue.id == transaction.id {
            await verification.unsafePayloadValue.finish()
        }
    }

    /// 환불이나 철회된 거래는 서버가 400으로 거절하므로 적립 경로로 넘기지 않습니다. 종료하지 않고 그대로 둡니다.
    private static func isRevoked(_ verification: VerificationResult<Transaction>) -> Bool {
        verification.unsafePayloadValue.revocationDate != nil
    }

    private func remember(_ verification: VerificationResult<Transaction>) -> AppStoreTransaction {
        let transaction = verification.unsafePayloadValue
        handedOut.withLock { $0[transaction.id] = transaction }
        return AppStoreTransaction(
            id: transaction.id,
            productID: transaction.productID,
            appAccountToken: transaction.appAccountToken,
            signedTransaction: verification.jwsRepresentation
        )
    }
}
