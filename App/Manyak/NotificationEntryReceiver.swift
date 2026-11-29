import ManyakNavigation
import UserNotifications

/// 사용자가 누른 알림을 외부 진입으로 바꿉니다. 앱이 시작할 때 알림 센터의 위임 객체로 둡니다.
///
/// 알림 데이터의 `deepLink`와 `recipientId`만 읽습니다. 종류와 식별자로 목적지를 대신 정하지 않습니다.
/// 앱이 앞에 있을 때의 표시와 알림 열기 분석 이벤트는 알림 작업이 이 객체에 더합니다.
final class NotificationEntryReceiver: NSObject, UNUserNotificationCenterDelegate, Sendable {
    private let inbox: ExternalEntryInbox

    init(inbox: ExternalEntryInbox) {
        self.inbox = inbox
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        guard response.actionIdentifier == UNNotificationDefaultActionIdentifier else { return }
        let userInfo = response.notification.request.content.userInfo
        let entry = ExternalEntry(
            pushDeepLink: userInfo["deepLink"] as? String,
            recipientId: userInfo["recipientId"] as? String
        )
        let inbox = inbox
        await MainActor.run { inbox.receive(entry) }
    }
}
