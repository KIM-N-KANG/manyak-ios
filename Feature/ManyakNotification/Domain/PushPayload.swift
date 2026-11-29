import Foundation
import ManyakAnalytics

/// 알림 데이터 최상위의 문자열 값입니다. 서버는 모든 값을 문자열로 싣습니다.
struct PushPayload: Equatable, Sendable {
    let type: String?
    let recipientId: String?
    let deepLink: String?
    let submissionId: String?
    let status: String?

    init(userInfo: [AnyHashable: Any]) {
        type = userInfo["type"] as? String
        recipientId = userInfo["recipientId"] as? String
        deepLink = userInfo["deepLink"] as? String
        submissionId = userInfo["submissionId"] as? String
        status = userInfo["status"] as? String
    }

    /// 앱이 앞에 있을 때 표시할지입니다. 수신 회원이 확인된 현재 회원일 때만 표시하고 억제 대상 검수 결과는 숨깁니다.
    ///
    /// - Parameter currentMemberId: 회원 세션이고 프로필이 도착했을 때만 값이 있습니다.
    func showsInForeground(currentMemberId: String?, suppressesModeration: (String, String) -> Bool) -> Bool {
        guard let currentMemberId, let recipientId, recipientId == currentMemberId else { return false }
        if type == "STORY_MODERATION_COMPLETED", let submissionId, let status,
            suppressesModeration(submissionId, status)
        {
            return false
        }
        return true
    }

    /// 알림을 누른 순간의 `client_notification_opened`입니다. 로그인 전이거나 다른 회원의 알림이라 홈으로 가도 보냅니다.
    var openedEvent: AnalyticsEvent? {
        AnalyticsEvent.notificationOpened(deepLink: deepLink, type: type)
    }
}

extension AnalyticsEvent {
    /// 푸시와 알림함 카드를 누른 순간의 이벤트입니다. 링크에 UTM 네 값이 모두 있고 종류가 있을 때만 만듭니다.
    /// UTM은 링크 쿼리의 값을 디코딩해 그대로 싣고 `notification_type`은 서버 종류 원문입니다.
    static func notificationOpened(deepLink: String?, type: String?) -> AnalyticsEvent? {
        guard let type, let deepLink, let items = URLComponents(string: deepLink)?.queryItems else { return nil }
        func value(_ name: String) -> String? {
            items.first { $0.name == name }?.value.flatMap { $0.isEmpty ? nil : $0 }
        }
        guard let source = value("utm_source"), let medium = value("utm_medium"),
            let campaign = value("utm_campaign"), let content = value("utm_content")
        else { return nil }
        return AnalyticsEvent(
            "client_notification_opened",
            [
                "utm_source": .string(source),
                "utm_medium": .string(medium),
                "utm_campaign": .string(campaign),
                "utm_content": .string(content),
                "notification_type": .string(type),
            ]
        )
    }
}
