import Observation

/// 실행마다 필수 동의를 마친 회원 화면이 처음 나타날 때의 알림 권한 단계입니다.
///
/// 권한이 미결정일 때만 시스템 요청 창을 띄우고 답을 기다립니다. 이미 답했으면 묻지 않고 끝냅니다.
/// 같은 실행에서 다시 로그인해도 다시 시작하지 않습니다. 단계가 끝나기 전에는 초대 안내와 광고 재질문을 띄우지 않습니다.
@MainActor
@Observable
public final class NotificationPermissionStep {
    /// 권한 단계가 끝났습니다. 거부도 끝난 것입니다.
    public private(set) var isSettled = false

    @ObservationIgnored private let authorizer: any NotificationAuthorizing
    @ObservationIgnored private var hasStarted = false

    public init(authorizer: any NotificationAuthorizing) {
        self.authorizer = authorizer
    }

    /// 회원 화면이 나타날 때 부릅니다. 실행에서 처음 부를 때만 권한을 읽고 필요하면 요청합니다.
    public func run() async {
        guard !hasStarted else { return }
        hasStarted = true
        let authorization = await authorizer.authorization()
        // 회원 화면이 그사이 사라졌으면(세션 종료) 로그인 화면 위에 요청 창을 띄우지 않고 다음 표시에서 다시 판정합니다.
        if Task.isCancelled {
            hasStarted = false
            return
        }
        if authorization == .notDetermined {
            _ = await authorizer.requestAuthorization()
        }
        isSettled = true
    }
}
