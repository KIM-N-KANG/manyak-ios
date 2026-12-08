import ManyakNavigation

/// 알림함 카드를 눌렀을 때 갈 곳입니다.
public enum InboxDestination: Equatable, Sendable {
    /// 알림함 위에 쌓습니다.
    case push([Route])
    /// 알림함을 연 탭의 스택을 루트로 되돌린 뒤 제작 탭 루트를 엽니다.
    case studio
}

extension InboxNotification {
    /// 허용된 `deepLink`를 푸시와 같은 해석기로 고르고, 해석하지 못하면 공지 ID, 스토리 ID 순서로 대체합니다.
    /// 모두 없으면 읽음만 기록하고 머뭅니다. 공지 상세는 알림함 위에 바로 쌓고 공지 목록을 거치지 않습니다.
    var destination: InboxDestination? {
        if let deepLink, let target = EntryLink.destination(forWebLink: deepLink) {
            switch target {
            case .tab(.studio):
                return .studio
            case .tab:
                break
            case .stack(let routes):
                return .push(routes.filter { $0 != .noticeList || routes.count == 1 })
            }
        }
        if let noticeId, !noticeId.isEmpty {
            return .push([.noticeDetail(noticeId: noticeId)])
        }
        if let storyId, !storyId.isEmpty {
            return .push([.storyDetail(storyId: storyId)])
        }
        return nil
    }
}
