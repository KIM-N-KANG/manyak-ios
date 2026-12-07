import Foundation

/// 서버 상품 목록의 한 상품입니다. 화면의 상품 이름은 App Store의 이름이 아니라 이 수량으로 그립니다.
public struct CreditProduct: Equatable, Sendable {
    /// 서버 상품 ID이자 App Store 상품 ID입니다.
    public let id: String
    public let baseCredits: Int
    public let bonusCredits: Int
    /// 적립 총량입니다. 적립 완료 안내에 씁니다.
    public let totalCredits: Int

    public init(id: String, baseCredits: Int, bonusCredits: Int, totalCredits: Int) {
        self.id = id
        self.baseCredits = baseCredits
        self.bonusCredits = bonusCredits
        self.totalCredits = totalCredits
    }
}

/// 구매 탭의 한 행입니다. 서버 수량과 App Store 표시 가격이 모두 있는 상품만 행이 됩니다.
public struct CreditOffer: Equatable, Sendable, Identifiable {
    public let product: CreditProduct
    /// App Store가 돌려준 표시 가격입니다. 통화 기호와 구분까지 그대로 씁니다.
    public let displayPrice: String

    public var id: String {
        product.id
    }

    public init(product: CreditProduct, displayPrice: String) {
        self.product = product
        self.displayPrice = displayPrice
    }
}

/// 구매 탭의 상품 영역입니다.
public enum CreditOfferList: Equatable, Sendable {
    case loading
    /// 서버 상품 목록이나 App Store 상품 조회가 실패했거나 둘 다 있는 상품이 없습니다. 고정 가격으로 채우지 않습니다.
    case failed
    case loaded([CreditOffer])
}

/// App Store의 거래 하나입니다. StoreKit 타입 대신 이 값만 `ManyakCredit` 밖으로 나갑니다.
public struct AppStoreTransaction: Equatable, Sendable {
    public let id: UInt64
    public let productID: String
    /// 결제를 시작할 때 넣은 회원 공개 식별자입니다. 앱 밖에서 시작한 구매면 없습니다.
    public let appAccountToken: UUID?
    /// 서버에 그대로 보내는 서명된 거래(JWS)입니다.
    public let signedTransaction: String

    public init(id: UInt64, productID: String, appAccountToken: UUID?, signedTransaction: String) {
        self.id = id
        self.productID = productID
        self.appAccountToken = appAccountToken
        self.signedTransaction = signedTransaction
    }
}

/// App Store 결제 시트의 결과입니다.
public enum AppStorePurchaseResult: Equatable, Sendable {
    case purchased(AppStoreTransaction)
    /// 사용자가 결제 시트를 닫았습니다. 안내하지 않습니다.
    case cancelled
    /// 보호자 승인(Ask to Buy)이나 추가 확인을 기다립니다. 승인되면 거래 갱신으로 들어옵니다.
    case pending
    /// 결제를 시작하지 못했거나 App Store가 실패로 끝냈습니다. 적립하지 않습니다.
    case failed
}

/// 거래 하나를 서버에 적립 요청한 최종 결과입니다.
public enum CreditingOutcome: Equatable, Sendable {
    /// 서버가 200으로 받았고 거래를 종료했습니다. 같은 거래의 재요청과 이미 처리된 주문도 여기입니다.
    case credited
    /// 서버가 400으로 거절했습니다. 거래를 종료하지 않고 이 실행의 같은 회원에게는 다시 보내지 않습니다.
    case rejected
    /// 5xx와 응답 유실이 재시도 한도까지 이어졌거나 다른 오류입니다. 거래가 남아 다음 시작과 복귀 때 다시 보냅니다.
    case unconfirmed
    /// 거래의 `appAccountToken`이 지금 회원이 아니거나 회원이 없습니다. 보내지 않고 그 회원이 돌아오면 보냅니다.
    case otherMember
}

/// 구매 탭에서 결제 한 건이 진행 중인 단계입니다. 진행 중에는 모든 가격 버튼을 잠급니다.
public enum PurchaseProgress: Equatable, Sendable {
    case idle
    /// App Store 결제 시트를 띄웠습니다.
    case paying(productID: String)
    /// 결제를 마치고 서버 적립을 기다립니다(적립 대기).
    case crediting(productID: String)

    var isBusy: Bool {
        self != .idle
    }
}

/// 결제 한 건이 끝난 뒤의 일회성 안내입니다. 결제 취소는 안내하지 않습니다.
public enum PurchaseNotice: Equatable, Sendable {
    /// 적립 완료입니다. 수치는 상품의 적립 총량이고, 상품 목록을 읽지 못해 모르면 `nil`입니다.
    case credited(totalCredits: Int?)
    /// 승인 대기입니다.
    case pending
    /// 서버가 거래를 거절했습니다.
    case rejected
    /// 적립을 아직 확인하지 못했습니다. 거래는 남아 다음 시작과 복귀 때 다시 보냅니다.
    case unconfirmed
    /// 결제를 시작하지 못했습니다.
    case failed
}
