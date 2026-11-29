import ManyakCommon
import UserNotifications

/// 알림 센터에서 이 앱의 알림을 지웁니다.
protocol DeliveredNotificationClearing: Sendable {
    func removeAll() async
}

struct SystemDeliveredNotifications: DeliveredNotificationClearing {
    func removeAll() async {
        let center = UNUserNotificationCenter.current()
        center.removeAllDeliveredNotifications()
        center.removeAllPendingNotificationRequests()
    }
}

/// 모든 세션 종료의 회원 정리 단계에서 기기 FCM 토큰과 알림 센터의 이 앱 알림을 지웁니다.
///
/// 이전 회원 대상 알림이 다음 회원의 기기에 남거나 도착하지 않게 하는 방어선입니다. 토큰 삭제가 실패하거나
/// 3초를 넘기면 미완료 표시를 남기고 정리는 성공으로 끝냅니다. 표시는 회원 세션이 아닐 때 다시 시도합니다.
public struct PushNotificationCleanup: UserScopedStore {
    static let deleteTimeout: Duration = .seconds(3)

    private let tokens: any PushTokenProviding
    private let clock: any AppClock
    private let pendingDeletion: DeviceTokenDeletionRecord
    private let notifications: any DeliveredNotificationClearing

    public init(tokens: any PushTokenProviding, clock: any AppClock, pendingDeletion: DeviceTokenDeletionRecord) {
        self.init(
            tokens: tokens,
            clock: clock,
            pendingDeletion: pendingDeletion,
            notifications: SystemDeliveredNotifications()
        )
    }

    init(
        tokens: any PushTokenProviding,
        clock: any AppClock,
        pendingDeletion: DeviceTokenDeletionRecord,
        notifications: any DeliveredNotificationClearing
    ) {
        self.tokens = tokens
        self.clock = clock
        self.pendingDeletion = pendingDeletion
        self.notifications = notifications
    }

    public var storeName: String {
        "notification-tray"
    }

    public func clearUserData() async -> Bool {
        await notifications.removeAll()
        await deleteDeviceToken()
        return true
    }

    /// 실행과 포그라운드 복귀 때 회원 세션이 아니면 부릅니다. 미완료 표시가 있을 때만 기기 토큰을 다시 지웁니다.
    public func retryPendingDeletion() async {
        guard pendingDeletion.isPending else { return }
        await deleteDeviceToken()
    }

    private func deleteDeviceToken() async {
        let deleted =
            await withDeadline(Self.deleteTimeout, clock: clock) { [tokens] in await tokens.deleteToken() } ?? false
        if deleted {
            pendingDeletion.clear()
        } else {
            pendingDeletion.mark()
        }
    }
}
