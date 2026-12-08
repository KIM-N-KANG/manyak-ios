import ManyakTesting
import Testing

@testable import ManyakNotification

@MainActor
struct PushNotificationCleanupTests {
    private let tokens = FakePushTokens(token: "token-a")
    private let notifications = FakeDeliveredNotifications()
    private let record = makeDeletionRecord()

    private func makeCleanup() -> PushNotificationCleanup {
        PushNotificationCleanup(
            tokens: tokens,
            clock: ManualClock(),
            pendingDeletion: record,
            notifications: notifications
        )
    }

    @Test("정리는 알림 센터를 비우고 기기 토큰을 지운다")
    func clearsNotificationsAndToken() async {
        #expect(await makeCleanup().clearUserData())
        #expect(notifications.removals == 1)
        #expect(tokens.deletes == 1)
        #expect(!record.isPending)
    }

    @Test("기기 토큰 삭제가 실패해도 정리는 성공이고 미완료 표시를 남긴 뒤 다시 시도로 지운다")
    func marksFailedDeletionAndRetries() async {
        tokens.setDeleteResult(false)
        let cleanup = makeCleanup()

        #expect(await cleanup.clearUserData())
        #expect(record.isPending)

        tokens.setDeleteResult(true)
        await cleanup.retryPendingDeletion()
        #expect(!record.isPending)
        #expect(tokens.deletes == 2)
    }

    @Test("미완료 표시가 없으면 다시 시도하지 않는다")
    func skipsRetryWithoutMark() async {
        await makeCleanup().retryPendingDeletion()
        #expect(tokens.deletes == 0)
    }
}
