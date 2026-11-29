import Foundation

/// 공지 태그입니다. 모르는 값이나 없으면 배지를 그리지 않습니다.
public enum NoticeTag: String, Equatable, Sendable {
    case service = "SERVICE"
    case update = "UPDATE"
    case maintenance = "MAINTENANCE"
    case event = "EVENT"
    case promotion = "PROMOTION"
}

/// 목록의 공지 한 줄입니다. 게시 시각을 읽지 못하면 날짜를 그리지 않고 새 공지로도 세지 않습니다.
public struct NoticeSummary: Equatable, Identifiable, Sendable {
    public let id: String
    public let title: String
    public let tag: NoticeTag?
    public let publishedAt: Date?
}

public struct NoticeDetail: Equatable, Sendable {
    public let id: String
    public let title: String
    public let tag: NoticeTag?
    /// 서버가 가공하지 않는 평문입니다. Markdown과 HTML로 해석하지 않습니다.
    public let body: String
    public let publishedAt: Date?
    public let updatedAt: Date?
}

public struct NoticePage: Equatable, Sendable {
    public let items: [NoticeSummary]
    /// 불투명한 다음 페이지 커서입니다. 없으면 마지막 페이지입니다.
    public let nextCursor: String?
}
