/// 검수 결과를 기다리거나 방금 보여 준 화면입니다. 앱이 앞에 있을 때 같은 결과의 알림을 표시하지 않는 데 씁니다.
///
/// 구현은 제작 기능이 둡니다. 그전에는 `NoModerationResultWatch`로 억제하지 않습니다.
@MainActor
public protocol ModerationResultWatching: AnyObject {
    /// 그 제출본 결과를 기다리는 화면이 보이는 중이거나 같은 결과를 보여 준 뒤 2분 안이면 `true`입니다.
    func suppressesNotification(submissionId: String, status: String) -> Bool
}

@MainActor
public final class NoModerationResultWatch: ModerationResultWatching {
    public init() {}

    public func suppressesNotification(submissionId: String, status: String) -> Bool {
        false
    }
}
