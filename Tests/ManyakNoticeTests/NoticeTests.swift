import Foundation
import ManyakTesting
import Testing

@testable import ManyakCommon
@testable import ManyakNotice

@MainActor
struct NoticeRuleTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test("게시 30일 안이고 읽지 않은 공지만 새 공지다")
    func unreadWithinThirtyDays() {
        #expect(notice("a", daysAgo: 30, now: now).isUnread(readIds: [], now: now))
        #expect(!notice("a", daysAgo: 30.01, now: now).isUnread(readIds: [], now: now))
        #expect(!notice("a", daysAgo: 1, now: now).isUnread(readIds: ["a"], now: now))
        #expect(!notice("a", daysAgo: nil, now: now).isUnread(readIds: [], now: now))
        #expect(notice("a", daysAgo: -1, now: now).isUnread(readIds: [], now: now))
    }

    @Test("수정일은 게시보다 늦고 한국 날짜가 다를 때만 보인다")
    func updatedDateOnlyOnDifferentSeoulDay() {
        // 2027-01-15 00:00 UTC는 한국 09:00입니다.
        let published = Date(timeIntervalSince1970: 1_800_000_000)
        func detail(updatedAfter hours: Double?) -> NoticeDetail {
            NoticeDetail(
                id: "a",
                title: "t",
                tag: nil,
                body: "",
                publishedAt: published,
                updatedAt: hours.map { published.addingTimeInterval($0 * 3600) }
            )
        }

        #expect(detail(updatedAfter: 2).shownUpdatedAt == nil)
        #expect(detail(updatedAfter: 48).shownUpdatedAt != nil)
        #expect(detail(updatedAfter: -48).shownUpdatedAt == nil)
        #expect(detail(updatedAfter: nil).shownUpdatedAt == nil)
    }

    @Test("읽음 기록은 최근 순서로 100개를 남기고 같은 ID는 앞으로 옮긴다")
    func readRecordKeepsRecentHundred() {
        let record = makeReadRecord()
        for index in 0..<101 {
            record.markRead("n\(index)")
        }
        record.markRead("n50")

        #expect(record.readIds.count == 100)
        #expect(record.readIds.first == "n50")
        #expect(!record.readIds.contains("n0"))
        #expect(record.readIds.filter { $0 == "n50" }.count == 1)
    }

    @Test("새 공지 배지는 첫 페이지와 읽음 기록으로 판정하고 조회 실패는 끈다")
    func unreadChecker() async {
        let api = FakeNoticeReading()
        let record = makeReadRecord()
        let clock = ManualClock()
        clock.setWallTime(now)
        api.setPage(after: nil, .success(NoticePage(items: [notice("a", daysAgo: 1, now: now)], nextCursor: nil)))
        let checker = NoticeUnreadChecker(reading: api, record: record, clock: clock)

        checker.refresh()
        #expect(await waitUntil { checker.hasUnread })

        record.markRead("a")
        #expect(!checker.hasUnread)

        api.setPage(after: nil, .failure(.network))
        record.markRead("b")
        checker.refresh()
        #expect(await waitUntil { api.pageRequests.count == 2 })
        #expect(!checker.hasUnread)
    }
}

@MainActor
struct NoticeStoreTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test("첫 페이지 뒤 끝에 닿으면 다음 페이지를 중복 없이 이어 붙인다")
    func appendsNextPage() async {
        let api = FakeNoticeReading()
        api.setPage(after: nil, .success(NoticePage(items: [notice("a", daysAgo: 1, now: now)], nextCursor: "c1")))
        api.setPage(
            after: "c1",
            .success(
                NoticePage(
                    items: [notice("a", daysAgo: 1, now: now), notice("b", daysAgo: 2, now: now)],
                    nextCursor: nil
                )
            )
        )
        let store = NoticeListStore(reading: api)

        store.send(.appeared)
        #expect(await waitUntil { store.state.load == .loaded })
        store.send(.reachEnd)

        #expect(await waitUntil { store.state.notices.map(\.id) == ["a", "b"] })
        #expect(store.state.nextCursor == nil)
    }

    @Test("다음 페이지 실패 뒤에는 자동으로 다시 읽지 않고 다시 시도로만 읽는다")
    func stopsAutoLoadAfterFailure() async {
        let api = FakeNoticeReading()
        api.setPage(after: nil, .success(NoticePage(items: [notice("a", daysAgo: 1, now: now)], nextCursor: "c1")))
        let store = NoticeListStore(reading: api)
        store.send(.appeared)
        #expect(await waitUntil { store.state.load == .loaded })

        store.send(.reachEnd)
        #expect(await waitUntil { store.state.loadMoreFailed })
        store.send(.reachEnd)
        #expect(await waitUntil { !store.hasRunningTasks })
        #expect(api.pageRequests == [nil, "c1"])

        api.setPage(after: "c1", .success(NoticePage(items: [notice("b", daysAgo: 1, now: now)], nextCursor: nil)))
        store.send(.retryMore)
        #expect(await waitUntil { store.state.notices.count == 2 && !store.state.loadMoreFailed })
    }

    @Test("새로고침이 실패해도 목록과 다음 페이지 읽기를 이어 간다")
    func refreshFailureKeepsPaging() async {
        let api = FakeNoticeReading()
        api.setPage(after: nil, .success(NoticePage(items: [notice("a", daysAgo: 1, now: now)], nextCursor: "c1")))
        let store = NoticeListStore(reading: api)
        store.send(.appeared)
        #expect(await waitUntil { store.state.load == .loaded })

        api.setPage(after: nil, .failure(.network))
        store.send(.pullToRefresh)
        #expect(await waitUntil { store.state.finishedPullToRefreshes == 1 })
        #expect(store.state.notices.map(\.id) == ["a"])
        #expect(!store.state.isLoadingMore)

        api.setPage(after: "c1", .success(NoticePage(items: [notice("b", daysAgo: 1, now: now)], nextCursor: nil)))
        store.send(.reachEnd)
        #expect(await waitUntil { store.state.notices.map(\.id) == ["a", "b"] })
    }

    @Test("첫 조회 실패는 실패 자리를 두고 다시 시도로 읽는다")
    func firstPageFailureAndRetry() async {
        let api = FakeNoticeReading()
        let store = NoticeListStore(reading: api)
        store.send(.appeared)
        #expect(await waitUntil { store.state.load == .failed })

        api.setPage(after: nil, .success(NoticePage(items: [], nextCursor: nil)))
        store.send(.retry)
        #expect(await waitUntil { store.state.load == .loaded && store.state.notices.isEmpty })
    }

    @Test("상세를 받으면 읽음을 기록하고 404와 실패는 기록하지 않는다")
    func detailMarksReadOnlyOnSuccess() async {
        let api = FakeNoticeReading()
        let record = makeReadRecord()
        let detail = NoticeDetail(id: "a", title: "t", tag: nil, body: "본문", publishedAt: now, updatedAt: nil)
        api.setDetail("a", .success(detail))
        api.setDetail("gone", .failure(.server(status: 404, code: "NOT_FOUND", requestId: nil)))

        let found = NoticeDetailStore(noticeId: "a", reading: api, record: record)
        found.send(.appeared)
        #expect(await waitUntil { found.state.load == .loaded(detail) })
        #expect(record.readIds == ["a"])

        let missing = NoticeDetailStore(noticeId: "gone", reading: api, record: record)
        missing.send(.appeared)
        #expect(await waitUntil { missing.state.load == .notFound })

        let failing = NoticeDetailStore(noticeId: "x", reading: api, record: record)
        failing.send(.appeared)
        #expect(await waitUntil { failing.state.load == .failed })
        #expect(record.readIds == ["a"])
    }
}
