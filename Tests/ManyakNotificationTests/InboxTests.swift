import Foundation
import ManyakAnalytics
import ManyakCommon
import ManyakNavigation
import ManyakTesting
import Synchronization
import Testing

@testable import ManyakNotification

private func item(
    _ id: String,
    category: NotificationCategory = .news,
    deepLink: String? = nil,
    noticeId: String? = nil,
    storyId: String? = nil,
    isRead: Bool = false,
    createdAt: Date? = Date(timeIntervalSince1970: 1_800_000_000)
) -> InboxNotification {
    InboxNotification(
        id: id,
        category: category,
        type: "NOTICE",
        title: id,
        body: "",
        deepLink: deepLink,
        storyId: storyId,
        noticeId: noticeId,
        noticeTag: nil,
        createdAt: createdAt,
        isRead: isRead
    )
}

struct InboxDestinationTests {
    @Test("허용된 링크를 먼저 쓰고 공지 상세는 목록 없이 쌓고 제작은 탭 이동이다")
    func resolvesDeepLinkFirst() {
        #expect(
            item("a", deepLink: "https://manyak.app/notices/n1").destination == .push([.noticeDetail(noticeId: "n1")])
        )
        #expect(item("a", deepLink: "https://manyak.app/notices").destination == .push([.noticeList]))
        #expect(item("a", deepLink: "https://manyak.app/studio", storyId: "s1").destination == .studio)
        #expect(
            item("a", deepLink: "https://manyak.app/my/credits?tab=history").destination
                == .push([.creditCharge(initialTab: .history)])
        )
    }

    @Test("링크를 해석하지 못하면 공지 ID, 스토리 ID 순서로 대체하고 모두 없으면 머문다")
    func fallsBackToIdentifiers() {
        #expect(
            item("a", deepLink: "https://evil.example/x", noticeId: "n1").destination
                == .push([.noticeDetail(noticeId: "n1")])
        )
        #expect(item("a", storyId: "s1").destination == .push([.storyDetail(storyId: "s1")]))
        #expect(item("a").destination == nil)
    }
}

struct InboxRelativeTimeTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
        return calendar
    }

    @Test("웹과 같은 경계로 상대 시각을 정한다")
    func boundaries() {
        // 2027-01-15 23:00 KST
        let now = Date(timeIntervalSince1970: 1_800_000_000 + 6 * 3600)
        func at(_ minutes: Double) -> InboxRelativeTime {
            InboxRelativeTime(at: now.addingTimeInterval(-minutes * 60), now: now, calendar: calendar)
        }
        #expect(at(0.5) == .justNow)
        #expect(at(59) == .minutes(59))
        #expect(at(719) == .hours(11))
        #expect(at(720) == .today)
        #expect(at(1440) == .yesterday)
        #expect(at(6 * 1440) == .days(6))
        if case .date = at(7 * 1440) {} else { Issue.record("7일 이상은 날짜") }
    }
}

@MainActor
struct InboxStoreTests {
    @Test("안 읽은 카드는 먼저 읽음으로 바꾸고 이동하며 수를 줄인다")
    func openMarksReadOptimistically() async {
        let api = FakeInboxRequests()
        api.pages[.news] = .success(InboxPage(items: [item("a", noticeId: "n1")], nextCursor: nil))
        api.unread = .success(UnreadCount(total: 1, news: 1, activity: 0))
        let counter = NotificationUnreadCounter(requests: api)
        let store = InboxStore(requests: api, counter: counter, analytics: NoAnalytics(), clock: ManualClock())
        store.send(.appeared)
        #expect(await waitUntil { store.state.page(.news).load == .loaded && counter.count.total == 1 })
        var effects = store.effects().makeAsyncIterator()

        api.unread = .success(.zero)
        store.send(.open(store.state.page(.news).items[0]))

        #expect(await effects.next() == .navigate(.push([.noticeDetail(noticeId: "n1")])))
        #expect(store.state.page(.news).items[0].isRead)
        #expect(await waitUntil { api.readIds == ["a"] })
    }

    @Test("밀어서 읽음은 이동하지 않고 한 번만 읽음을 보내며 수를 줄인다")
    func swipeMarksReadWithoutNavigating() async {
        let api = FakeInboxRequests()
        api.pages[.news] = .success(InboxPage(items: [item("a", noticeId: "n1")], nextCursor: nil))
        api.unread = .success(UnreadCount(total: 1, news: 1, activity: 0))
        let counter = NotificationUnreadCounter(requests: api)
        let store = InboxStore(requests: api, counter: counter, analytics: NoAnalytics(), clock: ManualClock())
        store.send(.appeared)
        #expect(await waitUntil { store.state.page(.news).load == .loaded && counter.count.total == 1 })
        var effects = store.effects().makeAsyncIterator()
        let unreadItem = store.state.page(.news).items[0]

        api.unread = .success(.zero)
        store.send(.markRead(unreadItem))

        #expect(await waitUntil { store.state.page(.news).items[0].isRead && counter.count.total == 0 })
        #expect(await waitUntil { api.readIds == ["a"] })

        // 밀기 전에 그린 행을 눌러도 다시 읽음을 보내지 않고, 첫 출력은 이 이동입니다.
        store.send(.open(unreadItem))
        #expect(await effects.next() == .navigate(.push([.noticeDetail(noticeId: "n1")])))
        #expect(api.readIds == ["a"])
    }

    @Test("모두 읽음이 실패하면 두 분류 목록과 수를 되돌리고 알린다")
    func readAllFailureRestores() async {
        let api = FakeInboxRequests()
        api.pages[.news] = .success(InboxPage(items: [item("a")], nextCursor: nil))
        api.unread = .success(UnreadCount(total: 1, news: 1, activity: 0))
        api.readAllResult = .failure(.network)
        let counter = NotificationUnreadCounter(requests: api)
        let store = InboxStore(requests: api, counter: counter, analytics: NoAnalytics(), clock: ManualClock())
        store.send(.appeared)
        #expect(await waitUntil { store.state.page(.news).load == .loaded && store.state.unread.total == 1 })
        var effects = store.effects().makeAsyncIterator()

        store.send(.readAll)

        #expect(await effects.next() == .readAllFailed)
        #expect(await waitUntil { !store.state.isReadingAll })
        #expect(!store.state.page(.news).items[0].isRead)
        #expect(store.state.unread.total == 1)
        #expect(store.state.page(.news).load == .loaded)
    }

    @Test("안 읽은 수 조회가 실패하면 0으로 둔다")
    func counterFailureIsZero() async {
        let api = FakeInboxRequests()
        api.unread = .success(UnreadCount(total: 3, news: 2, activity: 1))
        let counter = NotificationUnreadCounter(requests: api)
        counter.refresh()
        #expect(await waitUntil { counter.count.total == 3 })

        api.unread = .failure(.network)
        counter.refresh()
        #expect(await waitUntil { counter.count == .zero })
    }

    @Test("응답의 분류는 요청한 분류이고 읽은 시각이 있으면 읽음이다")
    func dtoMapsRequestedCategory() throws {
        let json =
            #"{"items":[{"notificationId":"a","category":"NEWS","type":"NOTICE","title":"t","body":"b","#
            + #""createdAt":"2026-11-29T01:00:00Z","readAt":"2026-11-29T02:00:00Z"}],"nextCursor":"c"}"#
        let dto = try JSONDecoder().decode(InboxPageDTO.self, from: Data(json.utf8))
        let page = dto.entity(.activity)
        #expect(page.items[0].category == .activity)
        #expect(page.items[0].isRead)
        #expect(page.nextCursor == "c")
    }

    @Test("읽음 뒤에 도착한 이전 조회 응답이 읽음을 되돌리지 않는다")
    func lateResponseKeepsRead() {
        var state = InboxState()
        state = InboxStore.reduce(state, .firstPageLoaded(.news, InboxPage(items: [item("a")], nextCursor: nil)))
        state = InboxStore.reduce(state, .markedRead("a"))
        state = InboxStore.reduce(state, .firstPageLoaded(.news, InboxPage(items: [item("a")], nextCursor: nil)))
        #expect(state.page(.news).items[0].isRead)

        state = InboxStore.reduce(state, .allMarkedRead(at: Date(timeIntervalSince1970: 1_900_000_000)))
        state = InboxStore.reduce(state, .firstPageLoaded(.news, InboxPage(items: [item("b")], nextCursor: nil)))
        #expect(state.page(.news).items[0].isRead)
    }

    @Test("활동 탭은 처음 고를 때만 읽는다")
    func loadsActivityOnFirstSelection() async {
        let api = FakeInboxRequests()
        api.pages[.news] = .success(InboxPage(items: [], nextCursor: nil))
        api.pages[.activity] = .success(InboxPage(items: [item("b", category: .activity)], nextCursor: nil))
        let store = InboxStore(
            requests: api,
            counter: NotificationUnreadCounter(requests: api),
            analytics: NoAnalytics(),
            clock: ManualClock()
        )
        store.send(.appeared)
        #expect(await waitUntil { store.state.page(.news).load == .loaded })

        store.send(.select(.activity))
        #expect(await waitUntil { store.state.page(.activity).load == .loaded })
        store.send(.select(.news))
        store.send(.select(.activity))
        #expect(await waitUntil { store.state.category == .activity })
        #expect(api.pageRequests.filter { $0 == .activity }.count == 1)
    }
}

@MainActor
private final class FakeInboxRequests: InboxRequesting {
    var pages: [NotificationCategory: DomainResult<InboxPage>] = [:]
    var unread: DomainResult<UnreadCount> = .success(.zero)
    var readAllResult: DomainResult<Void> = .success(())
    private(set) var readIds: [String] = []
    private(set) var pageRequests: [NotificationCategory] = []

    func page(
        _ category: NotificationCategory,
        after cursor: String?
    ) async throws(CancellationError)
        -> DomainResult<InboxPage>
    {
        pageRequests.append(category)
        return pages[category] ?? .failure(.network)
    }

    func unreadCount() async throws(CancellationError) -> DomainResult<UnreadCount> {
        unread
    }

    func markRead(_ id: String) async throws(CancellationError) -> DomainResult<Void> {
        readIds.append(id)
        return .success(())
    }

    func markAllRead() async throws(CancellationError) -> DomainResult<Void> {
        readAllResult
    }
}

private struct NoAnalytics: AnalyticsTracking {
    func track(_ event: AnalyticsEvent) {}
}
