import Foundation
import ManyakCommon
import ManyakNetwork

/// 초대 코드 조회와 등록 요청입니다.
public struct InviteAPI: Sendable {
    private let client: AuthorizedHTTPClient

    public init(client: AuthorizedHTTPClient) {
        self.client = client
    }

    func invite() async throws(CancellationError) -> DomainResult<InviteInfo> {
        try await client.send(HTTPRequest(.get, "users/me/invite"), decoding: InviteDTO.self).map(\.entity)
    }

    /// 서버가 앞뒤 공백을 빼고 대문자로 바꾸지만 화면도 같은 규칙으로 보냅니다.
    func redeem(_ code: String) async throws(CancellationError) -> DomainResult<InviteRedemption> {
        try await client.send(
            HTTPRequest(.post, "users/me/invite/redeem", body: RedeemBody(code: code)),
            decoding: RedeemDTO.self
        )
        .map { InviteRedemption(amount: $0.amount) }
    }
}

struct InviteDTO: Decodable, Sendable {
    let inviteCode: String?
    let monthlyRewardCount: Int?
    let monthlyRewardLimit: Int?

    var entity: InviteInfo {
        InviteInfo(code: inviteCode, monthlyRewardCount: monthlyRewardCount, monthlyRewardLimit: monthlyRewardLimit)
    }
}

struct RedeemBody: Encodable, Sendable {
    let code: String
}

struct RedeemDTO: Decodable, Sendable {
    let amount: Int
}

extension InviteAPI: InviteRequests {}
