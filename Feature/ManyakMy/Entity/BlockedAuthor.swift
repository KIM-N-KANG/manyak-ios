import Foundation

/// 회원이 차단한 제작자 한 명입니다. 닉네임과 이미지는 차단할 때가 아니라 지금 값입니다.
public struct BlockedAuthor: Identifiable, Equatable, Sendable {
    /// 차단 항목의 식별자입니다. 제작자 식별자는 서버가 주지 않습니다.
    public let id: String
    let nickname: String
    let profileImageURL: URL?
    let blockedAt: Date?
}

public struct BlockedAuthorPage: Equatable, Sendable {
    let items: [BlockedAuthor]
    /// 마지막 페이지면 `nil`입니다. 해석하지 않고 다음 요청에 그대로 보냅니다.
    let nextCursor: String?
}
