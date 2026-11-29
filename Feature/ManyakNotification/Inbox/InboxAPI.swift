import Foundation
import ManyakCommon
import ManyakNetwork

/// 회원 알림함 요청입니다.
protocol InboxRequesting: Sendable {
    func page(
        _ category: NotificationCategory,
        after cursor: String?
    ) async throws(CancellationError)
        -> DomainResult<InboxPage>
    func unreadCount() async throws(CancellationError) -> DomainResult<UnreadCount>
    func markRead(_ id: String) async throws(CancellationError) -> DomainResult<Void>
    func markAllRead() async throws(CancellationError) -> DomainResult<Void>
}

/// `users/me/notifications`의 목록, 안 읽은 수, 한 건 읽음과 모두 읽음입니다.
///
/// 모든 요청을 한 줄로 차례대로 보냅니다. 읽음 요청 전에 시작한 목록 조회의 응답이 읽음 뒤에 도착해 읽음 표시를
/// 되돌리지 않게 하려는 것입니다. 페이지 크기는 서버 기본값(20건)입니다.
public final class InboxAPI: InboxRequesting {
    private let client: AuthorizedHTTPClient
    private let queue = SerialRequests()

    public init(client: AuthorizedHTTPClient) {
        self.client = client
    }

    func page(
        _ category: NotificationCategory,
        after cursor: String?
    ) async throws(CancellationError)
        -> DomainResult<InboxPage>
    {
        var query = [URLQueryItem(name: "category", value: category.rawValue)]
        if let cursor { query.append(URLQueryItem(name: "cursor", value: cursor)) }
        let request = HTTPRequest(.get, "users/me/notifications", query: query)
        return try await queue.run { [client] () throws(CancellationError) in
            try await client.send(request, decoding: InboxPageDTO.self).map { $0.entity(category) }
        }
    }

    func unreadCount() async throws(CancellationError) -> DomainResult<UnreadCount> {
        try await queue.run { [client] () throws(CancellationError) in
            try await client.send(
                HTTPRequest(.get, "users/me/notifications/unread-count"),
                decoding: UnreadCountDTO.self
            ).map(\.entity)
        }
    }

    func markRead(_ id: String) async throws(CancellationError) -> DomainResult<Void> {
        try await queue.run { [client] () throws(CancellationError) in
            try await client.send(HTTPRequest(.post, "users/me/notifications/\(id)/read"))
        }
    }

    /// 분류를 보내지 않아 두 분류 모두 읽음으로 바꿉니다.
    func markAllRead() async throws(CancellationError) -> DomainResult<Void> {
        try await queue.run { [client] () throws(CancellationError) in
            try await client.send(HTTPRequest(.post, "users/me/notifications/read-all"))
        }
    }
}

/// 요청을 들어온 순서대로 하나씩 실행합니다. 앞 요청이 끝나야 다음 요청을 보냅니다.
actor SerialRequests {
    private var tail: Task<Void, Never>?

    func run<T: Sendable>(
        _ operation: @escaping @Sendable () async throws(CancellationError) -> T
    ) async throws(CancellationError) -> T {
        let previous = tail
        let task = Task { () -> Result<T, CancellationError> in
            await previous?.value
            do throws(CancellationError) {
                return .success(try await operation())
            } catch {
                return .failure(error)
            }
        }
        tail = Task { _ = await task.value }
        let result = await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
        return try result.get()
    }
}

struct InboxPageDTO: Decodable, Sendable {
    struct Item: Decodable, Sendable {
        let notificationId: String
        let type: String
        let title: String
        let body: String?
        let deepLink: String?
        let storyId: String?
        let noticeId: String?
        let noticeTag: String?
        let createdAt: String?
        let readAt: String?
    }

    let items: [Item]
    let nextCursor: String?

    /// 항목의 분류는 응답 값이 아니라 요청한 분류를 씁니다.
    func entity(_ category: NotificationCategory) -> InboxPage {
        InboxPage(
            items: items.map {
                InboxNotification(
                    id: $0.notificationId,
                    category: category,
                    type: $0.type,
                    title: $0.title,
                    body: $0.body ?? "",
                    deepLink: $0.deepLink,
                    storyId: $0.storyId,
                    noticeId: $0.noticeId,
                    noticeTag: $0.noticeTag,
                    createdAt: $0.createdAt.flatMap(ServerJSON.date(from:)),
                    isRead: $0.readAt != nil
                )
            },
            nextCursor: nextCursor
        )
    }
}

struct UnreadCountDTO: Decodable, Sendable {
    let total: Int
    let news: Int
    let activity: Int

    var entity: UnreadCount {
        UnreadCount(total: total, news: news, activity: activity)
    }
}
