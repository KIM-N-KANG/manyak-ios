import ManyakAnalytics

/// 구매 실패 이벤트의 `reason` 값입니다. 취소와 승인 대기는 오류가 아니지만 결제가 끝나지 않은 사유라 같은 이벤트의 값으로 나눕니다.
enum PurchaseFailureReason: String {
    /// 사용자가 App Store 결제 시트를 닫았습니다.
    case canceled
    /// 구매 요청(Ask to Buy) 같은 승인을 기다립니다. 승인되면 재전송 경로의 구매 완료로 이어집니다.
    case pending
    /// App Store가 결제를 실패로 끝냈습니다.
    case storeError = "store_error"
    /// 서버가 400으로 거절했습니다.
    case rejected
    /// 5xx와 응답 유실이 재전송 한도까지 이어졌거나 다른 오류로 적립을 확인하지 못했습니다.
    case unconfirmed
}

/// 구매 완료 이벤트의 `source` 값입니다. 결제 직후 바로 끝난 적립과 뒤늦게 끝난 적립을 나눠 전환율을 계산합니다.
enum PurchaseCreditSource: String {
    /// 이 실행에서 구매 탭이 연 결제가 끝난 뒤 첫 적립 요청에서 적립됐습니다.
    case purchase
    /// 앱 시작, 포그라운드 복귀, 회원 변경 때의 재전송이나 승인 뒤 같은 거래 갱신으로 적립됐습니다.
    case resend
}

/// 이프 구매의 분석 이벤트입니다. 상품 ID만 싣고 가격, 통화, 거래 ID와 서명 값은 보내지 않습니다.
extension AnalyticsEvent {
    static func creditChargePurchaseRequested(productID: String) -> AnalyticsEvent {
        AnalyticsEvent("client_creditCharge_purchase_requested", ["product_id": .string(productID)])
    }

    static func creditChargePurchaseSucceeded(productID: String, source: PurchaseCreditSource) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_creditCharge_purchase_requested_succeeded",
            ["product_id": .string(productID), "source": .string(source.rawValue)]
        )
    }

    static func creditChargePurchaseFailed(productID: String, reason: PurchaseFailureReason) -> AnalyticsEvent {
        AnalyticsEvent(
            "client_creditCharge_purchase_requested_failed",
            ["product_id": .string(productID), "reason": .string(reason.rawValue)]
        )
    }
}
