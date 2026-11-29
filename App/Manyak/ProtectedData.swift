import UIKit

/// 기기의 보호 데이터입니다. 첫 잠금 해제 전에는 UserDefaults가 비어 보이고 Keychain과 보호 파일을 읽지 못합니다.
enum ProtectedData {
    /// 지금 접근할 수 있으면 바로, 아니면 접근할 수 있게 될 때 돌아옵니다.
    @MainActor
    static func available() async {
        // 확인과 기다림 사이에 풀리는 알림을 놓치지 않게 먼저 구독합니다.
        let unlocks = NotificationCenter.default.notifications(
            named: UIApplication.protectedDataDidBecomeAvailableNotification
        )
        guard !UIApplication.shared.isProtectedDataAvailable else { return }
        for await _ in unlocks {
            return
        }
    }
}
