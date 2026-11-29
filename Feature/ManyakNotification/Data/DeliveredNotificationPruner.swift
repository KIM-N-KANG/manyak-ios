import UserNotifications

/// 알림 센터에 남은 이 앱의 알림 하나입니다.
struct DeliveredNotification: Equatable, Sendable {
    let id: String
    let recipientId: String?
}

protocol DeliveredNotificationCenter: Sendable {
    func delivered() async -> [DeliveredNotification]
    func remove(_ ids: [String]) async
}

struct SystemDeliveredNotificationCenter: DeliveredNotificationCenter {
    func delivered() async -> [DeliveredNotification] {
        await UNUserNotificationCenter.current().deliveredNotifications().map {
            DeliveredNotification(
                id: $0.request.identifier,
                recipientId: $0.request.content.userInfo["recipientId"] as? String
            )
        }
    }

    func remove(_ ids: [String]) async {
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ids)
    }
}

/// 실행과 포그라운드 복귀 때 알림 센터에 남은 다른 회원의 알림을 지웁니다.
///
/// 배경과 종료 상태에서는 시스템이 수신자를 대조하지 않고 표시하므로 앱이 앞에 올 때 정리합니다.
public struct DeliveredNotificationPruner: Sendable {
    private let center: any DeliveredNotificationCenter

    public init() {
        self.init(center: SystemDeliveredNotificationCenter())
    }

    init(center: any DeliveredNotificationCenter) {
        self.center = center
    }

    /// 수신 회원이 `memberId`가 아니거나 없는 알림을 지웁니다. 회원 세션이 아니면 `nil`을 넘겨 모두 지웁니다.
    /// 회원 세션이지만 프로필이 아직 없으면 부르지 않고 프로필이 도착한 뒤 부릅니다.
    public func prune(keepingRecipient memberId: String?) async {
        let stale = await center.delivered().filter { memberId == nil || $0.recipientId != memberId }
        guard !stale.isEmpty else { return }
        await center.remove(stale.map(\.id))
    }
}
