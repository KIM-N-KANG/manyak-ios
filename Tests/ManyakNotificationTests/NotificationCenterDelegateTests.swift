import ManyakAnalytics
import ManyakCommon
import ManyakNavigation
import Synchronization
import Testing

@testable import ManyakNotification

@MainActor
struct NotificationCenterDelegateTests {
    private let analytics = RecordingAnalytics()
    private let moderation = WatchingModeration()

    private func makeDelegate(
        memberId: String?,
        arrivals: @escaping @MainActor () -> Void = {},
        opened: @escaping @MainActor (ExternalEntry) -> Void = { _ in }
    ) -> NotificationCenterDelegate {
        NotificationCenterDelegate(
            currentMemberId: { memberId },
            moderation: { [moderation] in moderation },
            analytics: analytics,
            onForegroundArrival: arrivals,
            onOpen: opened
        )
    }

    @Test("현재 회원의 알림만 안 읽은 수를 다시 읽게 하고 배너와 목록으로 표시한다")
    func presentsOnlyCurrentMember() {
        var count = 0
        let delegate = makeDelegate(memberId: "m1", arrivals: { count += 1 })

        let mine = delegate.foregroundOptions(for: PushPayload(userInfo: ["type": "NOTICE", "recipientId": "m1"]))
        let other = delegate.foregroundOptions(for: PushPayload(userInfo: ["type": "NOTICE", "recipientId": "m2"]))

        #expect(mine.contains(.banner) && mine.contains(.list))
        #expect(other.isEmpty)
        #expect(count == 1)
    }

    @Test("회원이 확인되기 전에는 표시하지 않고 안 읽은 수도 다시 읽지 않는다")
    func hidesBeforeMemberConfirmed() {
        var count = 0
        let delegate = makeDelegate(memberId: nil, arrivals: { count += 1 })

        #expect(delegate.foregroundOptions(for: PushPayload(userInfo: ["recipientId": "m1"])).isEmpty)
        #expect(count == 0)
    }

    @Test("억제 대상 검수 결과는 안 읽은 수만 다시 읽고 표시하지 않는다")
    func suppressedModerationStillRefreshesCount() {
        var count = 0
        moderation.suppressed = ["s1"]
        let delegate = makeDelegate(memberId: "m1", arrivals: { count += 1 })
        let payload = PushPayload(userInfo: [
            "type": "STORY_MODERATION_COMPLETED", "recipientId": "m1", "submissionId": "s1", "status": "REJECTED",
        ])

        #expect(delegate.foregroundOptions(for: payload).isEmpty)
        #expect(count == 1)
    }

    @Test("누른 알림은 다른 회원이어도 열기 이벤트를 보내고 외부 진입으로 넘긴다")
    func openTracksAndForwards() {
        var entries: [ExternalEntry] = []
        let delegate = makeDelegate(memberId: nil, opened: { entries.append($0) })
        let deepLink =
            "https://manyak.app/studio?utm_source=push&utm_medium=push&utm_campaign=x&utm_content=story_taken_down"

        delegate.open(PushPayload(userInfo: ["type": "STORY_TAKEN_DOWN", "recipientId": "m2", "deepLink": deepLink]))

        #expect(analytics.names == ["client_notification_opened"])
        #expect(entries == [ExternalEntry(pushDeepLink: deepLink, recipientId: "m2")])
    }
}

@MainActor
private final class WatchingModeration: ModerationResultWatching {
    var suppressed: Set<String> = []

    func suppressesNotification(submissionId: String, status: String) -> Bool {
        suppressed.contains(submissionId)
    }
}

private final class RecordingAnalytics: AnalyticsTracking {
    private let events = Mutex<[String]>([])

    var names: [String] {
        events.withLock { $0 }
    }

    func track(_ event: AnalyticsEvent) {
        events.withLock { $0.append(event.name) }
    }
}
