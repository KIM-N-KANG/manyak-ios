import ManyakCreate
import UIKit
import UserNotifications

/// 앱 수명 조립 객체를 한 번 만들고 시스템의 앱 위임 호출을 받습니다.
///
/// Firebase Messaging의 앱 위임 가로채기를 껐으므로 APNs 기기 토큰은 여기서 받아 넘깁니다.
final class AppDelegate: NSObject, UIApplicationDelegate {
    let services = AppServices()

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // 지난 실행이 종료로 남긴 일반 제작 이미지 임시 파일을 폼을 열기 전에 지웁니다.
        GeneralImageFiles.clearDirectory()
        // 알림을 눌러 앱이 처음 시작될 때도 응답을 받도록 실행이 끝나기 전에 위임 객체를 둡니다.
        UNUserNotificationCenter.current().delegate = services.notificationResponder
        // 세션 판정과 종료 요청은 화면 수명과 관계없이 앱 수명 동안 돕니다.
        Task { await services.run() }
        // 알림 권한과 관계없이 실행마다 등록을 요청합니다. 실패하면 푸시만 받지 못하고 다음 실행에서 다시 요청합니다.
        application.registerForRemoteNotifications()
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let pushTokens = services.pushTokens
        Task { await pushTokens.setAPNsToken(deviceToken) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {}
}
