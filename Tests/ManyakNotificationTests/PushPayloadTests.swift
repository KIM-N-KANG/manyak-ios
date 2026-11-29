import ManyakAnalytics
import Synchronization
import Testing

@testable import ManyakNotification

struct PushPayloadTests {
    private let deepLink =
        "https://manyak.app/notices/n1?utm_source=push&utm_medium=push&utm_campaign=c%201&utm_content=notice"

    @Test("앞에서는 확인된 현재 회원의 알림만 표시한다")
    func showsOnlyCurrentMember() {
        let payload = PushPayload(userInfo: ["type": "NOTICE", "recipientId": "m1"])

        #expect(payload.showsInForeground(currentMemberId: "m1") { _, _ in false })
        #expect(!payload.showsInForeground(currentMemberId: "m2") { _, _ in false })
        #expect(!payload.showsInForeground(currentMemberId: nil) { _, _ in false })
        #expect(!PushPayload(userInfo: ["type": "NOTICE"]).showsInForeground(currentMemberId: "m1") { _, _ in false })
    }

    @Test("억제 대상 검수 결과는 표시하지 않는다")
    func suppressesWatchedModerationResult() {
        let payload = PushPayload(userInfo: [
            "type": "STORY_MODERATION_COMPLETED", "recipientId": "m1", "submissionId": "s1", "status": "APPROVED",
        ])

        #expect(!payload.showsInForeground(currentMemberId: "m1") { $0 == "s1" && $1 == "APPROVED" })
        #expect(payload.showsInForeground(currentMemberId: "m1") { _, _ in false })
    }

    @Test("알림 열기 이벤트는 UTM 네 값을 디코딩해 종류와 함께 싣는다")
    func openedEventCarriesUTM() {
        let event = PushPayload(userInfo: ["type": "NOTICE", "deepLink": deepLink]).openedEvent

        #expect(event?.name == "client_notification_opened")
        #expect(event?.properties["utm_campaign"] == .string("c 1"))
        #expect(event?.properties["utm_source"] == .string("push"))
        #expect(event?.properties["notification_type"] == .string("NOTICE"))
    }

    @Test("링크나 UTM이 없으면 알림 열기 이벤트를 보내지 않는다")
    func noEventWithoutUTM() {
        #expect(PushPayload(userInfo: ["type": "NOTICE"]).openedEvent == nil)
        #expect(PushPayload(userInfo: ["type": "NOTICE", "deepLink": "https://manyak.app/studio"]).openedEvent == nil)
        #expect(PushPayload(userInfo: ["deepLink": deepLink]).openedEvent == nil)
    }
}

struct DeliveredNotificationPrunerTests {
    @Test("현재 회원이 아닌 알림과 수신자 없는 알림만 지운다")
    func prunesOtherRecipients() async {
        let center = FakeDeliveredCenter([
            DeliveredNotification(id: "a", recipientId: "m1"),
            DeliveredNotification(id: "b", recipientId: "m2"),
            DeliveredNotification(id: "c", recipientId: nil),
        ])

        await DeliveredNotificationPruner(center: center).prune(keepingRecipient: "m1")

        #expect(center.removed == ["b", "c"])
    }

    @Test("회원 세션이 아니면 모두 지운다")
    func prunesAllWithoutMember() async {
        let center = FakeDeliveredCenter([DeliveredNotification(id: "a", recipientId: "m1")])

        await DeliveredNotificationPruner(center: center).prune(keepingRecipient: nil)

        #expect(center.removed == ["a"])
    }
}

private final class FakeDeliveredCenter: DeliveredNotificationCenter {
    private let notifications: [DeliveredNotification]
    private let removedIds = Mutex<[String]>([])

    init(_ notifications: [DeliveredNotification]) {
        self.notifications = notifications
    }

    var removed: [String] {
        removedIds.withLock { $0 }
    }

    func delivered() async -> [DeliveredNotification] {
        notifications
    }

    func remove(_ ids: [String]) async {
        removedIds.withLock { $0.append(contentsOf: ids) }
    }
}
