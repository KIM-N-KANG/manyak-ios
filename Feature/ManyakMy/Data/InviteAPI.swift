import Foundation
import ManyakCommon
import ManyakNetwork

/// 내 초대 코드와 이번 달 보상 횟수입니다. 셋 다 있어야 횟수 줄을 보입니다.
public struct InviteInfo: Equatable, Sendable {
    public let code: String?
    public let monthlyRewardCount: Int?
    public let monthlyRewardLimit: Int?

    public init(code: String?, monthlyRewardCount: Int?, monthlyRewardLimit: Int?) {
        self.code = code
        self.monthlyRewardCount = monthlyRewardCount
        self.monthlyRewardLimit = monthlyRewardLimit
    }
}

/// 받은 초대 코드 등록의 결과입니다. 제출자가 이번 달 상한이면 `amount`가 0인 성공입니다.
public struct InviteRedemption: Equatable, Sendable {
    public let amount: Int
}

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

/// 초대 코드 입력 규칙입니다. 영문과 숫자만 남기고 대문자로 바꿔 8자에서 멈춥니다.
enum InviteCode {
    static let length = 8

    static func sanitized(_ input: String) -> String {
        String(input.filter { $0.isASCII && ($0.isLetter || $0.isNumber) }.uppercased().prefix(length))
    }
}

/// 초대 코드 등록 실패의 사유입니다. 화면 문구와 분석 `error_type`을 정합니다.
public enum InviteRedeemFailure: Error, Equatable, Sendable {
    case empty
    case notFound
    case selfCode
    case alreadyRedeemed
    case failed(DomainError)

    init(_ error: DomainError) {
        switch error {
        case .server(400, _, _), .server(404, _, _): self = .notFound
        case .server(409, "INVITE_SELF_CODE", _): self = .selfCode
        case .server(409, "INVITE_ALREADY_REDEEMED", _): self = .alreadyRedeemed
        default: self = .failed(error)
        }
    }

    /// 분석 기준의 `error_type`입니다. 빈 입력은 요청하지 않으므로 보내지 않습니다.
    var analyticsErrorType: String? {
        switch self {
        case .empty: nil
        case .notFound: "not_found"
        case .selfCode: "self_code"
        case .alreadyRedeemed: "already_redeemed"
        case .failed(.network): "network"
        case .failed: "server"
        }
    }
}
