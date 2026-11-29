import ManyakDesignSystem
import SwiftUI

@main
struct ManyakApp: App {
    private let services: AppServices
    @State private var toast = ManyakToastCenter()

    init() {
        let services = AppServices()
        self.services = services
        // 세션 판정과 종료 요청은 화면 수명과 관계없이 앱 수명 동안 돕니다.
        Task { await services.run() }
    }

    var body: some Scene {
        WindowGroup {
            root
                .manyakImageLoader(services.imageLoader)
                .manyakToastOverlay(toast)
                .manyakTheme()
                .manyakThemeMode(services.themeModes)
                .onOpenURL { url in
                    // 제공자 로그인의 복귀를 먼저 SDK에 넘깁니다. 앱 열기 진입은 `false`인 URL만 해석합니다.
                    _ = services.providers.handle(url)
                }
        }
    }

    @ViewBuilder
    private var root: some View {
        #if DEBUG
            if let preview = DebugPreview.launched {
                preview.screen
            } else if UserDefaults.standard.bool(forKey: "debugShell") {
                // 세션과 동의 상태로 루트를 고르지 않고 메인 셸만 그립니다. 기기에 남은 로그인 상태를 지키며 셸을 확인할 때 씁니다.
                // 세션 판정과 토큰 재발급은 평소처럼 돌고, 마이의 로그아웃은 실제 세션을 지우지만 화면은 셸에 남습니다.
                MainShell(services: services)
            } else {
                RootView(services: services)
            }
        #else
            RootView(services: services)
        #endif
    }
}
