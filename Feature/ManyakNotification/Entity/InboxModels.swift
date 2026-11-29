import Foundation

/// 알림함의 분류입니다. 최초 진입은 소식입니다.
public enum NotificationCategory: String, CaseIterable, Hashable, Sendable {
    case news = "NEWS"
    case activity = "ACTIVITY"
}

/// 알림함 카드 하나입니다. 발송 시점의 사본이라 원 공지와 스토리가 바뀌어도 그대로입니다.
public struct InboxNotification: Equatable, Identifiable, Sendable {
    public let id: String
    public let category: NotificationCategory
    /// 서버 원문입니다. 라벨에만 쓰고 모르는 값은 라벨을 숨깁니다.
    public let type: String
    public let title: String
    public let body: String
    public let deepLink: String?
    public let storyId: String?
    public let noticeId: String?
    public let noticeTag: String?
    public let createdAt: Date?
    public var isRead: Bool
}

public struct InboxPage: Equatable, Sendable {
    public let items: [InboxNotification]
    public let nextCursor: String?
}

/// 안 읽은 알림 수입니다. 헤더 점, 분류 탭 점과 모두 읽음 버튼이 같은 값을 봅니다.
public struct UnreadCount: Equatable, Sendable {
    public var total: Int
    public var news: Int
    public var activity: Int

    public static let zero = UnreadCount(total: 0, news: 0, activity: 0)

    public func count(for category: NotificationCategory) -> Int {
        switch category {
        case .news: news
        case .activity: activity
        }
    }

    /// 한 건 읽음의 낙관적 반영입니다. 0 아래로 내려가지 않습니다.
    func readingOne(in category: NotificationCategory) -> UnreadCount {
        var count = self
        count.total = max(0, total - 1)
        switch category {
        case .news: count.news = max(0, news - 1)
        case .activity: count.activity = max(0, activity - 1)
        }
        return count
    }
}
