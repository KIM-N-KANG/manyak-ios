import ManyakAnalytics
import ManyakCommon
import ManyakNavigation
import UserNotifications

/// 앱 전체에 하나인 알림 센터 위임 객체입니다. 앱 타깃이 실행이 끝나기 전에 지정합니다.
///
/// 앱이 앞에 있을 때는 메모리의 현재 회원 값과 검수 화면 관찰 값만으로 표시를 정하고 네트워크를 기다리지 않습니다.
/// 누른 알림은 `deepLink`와 `recipientId`만 읽어 외부 진입으로 넘깁니다. 종류와 식별자로 목적지를 대신 정하지 않습니다.
public final class NotificationCenterDelegate: NSObject, UNUserNotificationCenterDelegate, Sendable {
    private let currentMemberId: @MainActor () -> String?
    private let moderation: @MainActor () -> any ModerationResultWatching
    private let analytics: any AnalyticsTracking
    private let onForegroundArrival: @MainActor () -> Void
    private let onOpen: @MainActor (ExternalEntry) -> Void

    /// - Parameters:
    ///   - currentMemberId: 회원 세션이고 프로필이 도착했을 때만 값이 있습니다.
    ///   - onForegroundArrival: 현재 회원의 알림이 앱이 앞에 있을 때 왔습니다. 안 읽은 수를 다시 읽습니다.
    ///   - onOpen: 누른 알림의 외부 진입입니다. 보류와 소비는 앱 타깃이 합니다.
    public init(
        currentMemberId: @escaping @MainActor () -> String?,
        moderation: @escaping @MainActor () -> any ModerationResultWatching,
        analytics: any AnalyticsTracking,
        onForegroundArrival: @escaping @MainActor () -> Void,
        onOpen: @escaping @MainActor (ExternalEntry) -> Void
    ) {
        self.currentMemberId = currentMemberId
        self.moderation = moderation
        self.analytics = analytics
        self.onForegroundArrival = onForegroundArrival
        self.onOpen = onOpen
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        let payload = PushPayload(userInfo: notification.request.content.userInfo)
        return await MainActor.run { foregroundOptions(for: payload) }
    }

    /// 표시 직전 판단입니다. 현재 회원이 확인되고 수신 회원과 같을 때만 안 읽은 수를 다시 읽기 시작하고, 억제 대상 검수 결과가
    /// 아니면 배너와 알림 목록으로 표시합니다. 소리는 서버가 실은 시스템 기본 소리를 그대로 씁니다.
    @MainActor
    func foregroundOptions(for payload: PushPayload) -> UNNotificationPresentationOptions {
        let memberId = currentMemberId()
        guard memberId != nil, payload.recipientId == memberId else { return [] }
        // 안 읽은 수는 결과를 기다리지 않고 다시 읽습니다. 억제한 검수 결과도 알림함에는 기록돼 있습니다.
        onForegroundArrival()
        let watch = moderation()
        let shows = payload.showsInForeground(currentMemberId: memberId) {
            watch.suppressesNotification(submissionId: $0, status: $1)
        }
        return shows ? [.banner, .list, .sound] : []
    }

    public func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
        let payload = PushPayload(userInfo: response.notification.request.content.userInfo)
        await MainActor.run { open(payload) }
    }

    /// 누른 알림을 외부 진입으로 넘깁니다. 로그인 전이거나 다른 회원의 알림이라 홈으로 가도 열기 이벤트를 보냅니다.
    @MainActor
    func open(_ payload: PushPayload) {
        if let event = payload.openedEvent {
            analytics.track(event)
        }
        onOpen(ExternalEntry(pushDeepLink: payload.deepLink, recipientId: payload.recipientId))
    }
}
