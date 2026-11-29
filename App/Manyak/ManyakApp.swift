import Foundation
import ManyakAnalytics
import ManyakAuth
import ManyakDesignSystem
import SwiftUI

@main
struct ManyakApp: App {
    // 앱 수명 동안 하나만 둡니다. 메인 셸과 조립 객체를 구현하면 그쪽으로 옮깁니다.
    private let imageLoader = ManyakImageLoader()
    @State private var toast = ManyakToastCenter()
    // 기기 ID와 회원 연결은 세션 조립에서 합니다. 그 전에는 이벤트를 쌓기만 하고 보내지 않습니다.
    private let analytics: Analytics
    // 카카오 SDK는 첫 화면과 URL 처리보다 먼저 초기화해야 해서 앱 시작에서 만듭니다.
    private let providers: ProviderSDK

    init() {
        #if DEBUG
            let isDebugBuild = true
        #else
            let isDebugBuild = false
        #endif
        // 크래시를 받으려면 첫 화면보다 먼저 초기화해야 합니다. 설정 파일이 없는 빌드는 크래시 리포트 없이 실행됩니다.
        let firebase = ManyakFirebase.configure()
        analytics = Analytics(
            configuration: AnalyticsConfiguration(
                infoDictionary: Bundle.main.infoDictionary ?? [:],
                isDebugBuild: isDebugBuild
            ),
            firebase: firebase
        )
        providers = ProviderSDK(
            configuration: ProviderConfiguration(infoDictionary: Bundle.main.infoDictionary ?? [:]),
            presentingViewController: PresentingViewController.top
        )
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .manyakImageLoader(imageLoader)
                .manyakToastOverlay(toast)
                .manyakTheme()
                .onOpenURL { url in
                    // 제공자 로그인의 복귀를 먼저 SDK에 넘깁니다. 앱 열기 진입은 `false`인 URL만 해석합니다.
                    _ = providers.handle(url)
                }
        }
    }
}
