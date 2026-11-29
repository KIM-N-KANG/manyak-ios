import Synchronization
import Testing

@testable import ManyakNotification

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
