import Foundation
import ManyakCommon
import ManyakNetwork

/// 상품 목록 조회입니다. 인증 없는 공개 조회라 인증 없는 클라이언트로 보냅니다.
public struct CreditProductAPI: CreditProductReader {
    private let client: HTTPClient

    public init(client: HTTPClient) {
        self.client = client
    }

    public func products() async throws(CancellationError) -> DomainResult<[CreditProduct]> {
        try await client.send(HTTPRequest(.get, "credits/products"), decoding: CreditProductsDTO.self)
            .map { $0.items.map(\.entity) }
    }
}

/// App Store 구매 적립 요청입니다. 응답 유실과 5xx의 재전송은 부르는 쪽이 같은 본문으로 합니다.
public struct AppStorePurchaseAPI: AppStorePurchaseCrediting {
    private let client: AuthorizedHTTPClient

    public init(client: AuthorizedHTTPClient) {
        self.client = client
    }

    public func creditAppStorePurchase(signedTransaction: String) async throws(CancellationError) -> DomainResult<Int> {
        try await client.send(
            HTTPRequest(
                .post,
                "users/me/credits/purchases/app-store",
                body: AppStorePurchaseRequestDTO(signedTransaction: signedTransaction)
            ),
            decoding: AppStorePurchaseResponseDTO.self
        )
        .map(\.balance)
    }
}

/// `GET credits/products` 응답입니다. 웹 가격 `webPriceKrw`는 앱에서 쓰지 않습니다.
struct CreditProductsDTO: Decodable, Sendable {
    struct Item: Decodable, Sendable {
        let productId: String
        let baseCredits: Int
        let bonusCredits: Int
        let totalCredits: Int

        var entity: CreditProduct {
            CreditProduct(
                id: productId,
                baseCredits: baseCredits,
                bonusCredits: bonusCredits,
                totalCredits: totalCredits
            )
        }
    }

    let items: [Item]
}

struct AppStorePurchaseRequestDTO: Encodable, Sendable {
    let signedTransaction: String
}

/// `POST users/me/credits/purchases/app-store` 응답입니다. 주문 ID는 앱에서 쓰지 않습니다.
struct AppStorePurchaseResponseDTO: Decodable, Sendable {
    let balance: Int
}
