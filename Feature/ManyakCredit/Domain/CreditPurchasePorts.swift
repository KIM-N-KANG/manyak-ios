import Foundation
import ManyakCommon

/// App Store 결제입니다. 구현은 StoreKit 2를 부르는 `StoreKitBilling` 하나이고 테스트는 대역을 씁니다.
public protocol AppStoreBilling: Sendable {
    /// 상품 ID별 표시 가격입니다. App Store에 없는 상품은 빠지고 조회가 실패하면 `nil`입니다.
    func displayPrices(for productIDs: [String]) async -> [String: String]?
    /// 결제 시트를 띄웁니다. 거래의 `appAccountToken`에 `appAccountToken`을 넣습니다.
    func purchase(productID: String, appAccountToken: UUID) async -> AppStorePurchaseResult
    /// 종료하지 않은 거래입니다.
    func unfinishedTransactions() async -> [AppStoreTransaction]
    /// 앱 밖이나 승인 대기 뒤에 생긴 거래입니다. 실행 직후 종료하지 않은 거래도 한 번 들어옵니다.
    func transactionUpdates() -> AsyncStream<AppStoreTransaction>
    /// 서버가 적립을 받은 거래만 종료합니다.
    func finish(_ transaction: AppStoreTransaction) async
}

/// 상품 목록 조회입니다. 인증 없는 공개 조회입니다.
public protocol CreditProductReader: Sendable {
    func products() async throws(CancellationError) -> DomainResult<[CreditProduct]>
}

/// App Store 구매 적립 요청입니다. 200이면 응답 본문과 관계없이 성공입니다.
public protocol AppStorePurchaseCrediting: Sendable {
    func creditAppStorePurchase(signedTransaction: String) async throws(CancellationError) -> DomainResult<Void>
}
