import ManyakDesignSystem
import ManyakNavigation
import SwiftUI

@main
struct ManyakApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    /// 앱 수명 객체는 앱 위임 객체가 한 번 만듭니다. APNs 기기 토큰을 받는 곳이 앱 위임 객체라서입니다.
    private var services: AppServices {
        appDelegate.services
    }

    var body: some Scene {
        // 장면 단위 상태(선택 탭 복원)는 장면 ID로 찾습니다. ID를 주지 않으면 SwiftUI가 뷰 타입 이름으로 만드는데
        // private 타입은 이름에 실행마다 바뀌는 주소가 들어가 시스템 종료 뒤 복원 값을 찾지 못합니다.
        WindowGroup(id: "main") {
            root
                .manyakImageLoader(services.imageLoader)
                .manyakToastOverlay(services.toast)
                .manyakTheme()
                .manyakThemeMode(services.themeModes)
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { services.appBecameActive() }
                }
                .onOpenURL { url in
                    // 제공자 로그인의 복귀는 SDK에 넘기고 앱 진입으로 해석하지 않습니다.
                    guard !services.providers.handle(url) else { return }
                    // 전용 스킴과 호스트가 아닌 URL은 진입이 아니라 화면을 바꾸지 않습니다.
                    if let entry = ExternalEntry(appLink: url) {
                        services.entries.receive(entry)
                    }
                }
        }
    }

    @ViewBuilder
    private var root: some View {
        #if DEBUG
            if let preview = DebugPreview.launched {
                preview.screen
            } else if UserDefaults.standard.bool(forKey: "debugStoryOnboarding") {
                // 기기의 가입 온보딩 표시를 건드리지 않고 온보딩을 그립니다. 마치면 완료 계기의 탭과 스택으로 셸을 그립니다.
                MemberRoot(
                    services: services,
                    initialTab: .home,
                    lastSelectedTab: .constant(nil),
                    onShellAppear: {},
                    forcesOnboarding: true
                )
            } else if UserDefaults.standard.bool(forKey: "debugShell") {
                // 세션과 동의 상태로 루트를 고르지 않고 메인 셸만 그립니다. 기기에 남은 로그인 상태를 지키며 셸을 확인할 때 씁니다.
                // 세션 판정과 토큰 재발급은 평소처럼 돌고, 마이의 로그아웃은 실제 세션을 지우지만 화면은 셸에 남습니다.
                // `-debugShellTab explore`처럼 처음 고를 탭을, `-debugShellRoute storySearch`나
                // `-debugShellRoute storyDetail:<스토리 ID>`, `chatRoom:<채팅 ID>`처럼 그 탭에 쌓을 화면을 정할 수 있습니다.
                MainShell(
                    services: services,
                    selectedTab: UserDefaults.standard.string(forKey: "debugShellTab").flatMap(MainTab.init(rawValue:))
                        ?? .home,
                    initialStack: Self.debugShellRoutes
                )
            } else {
                RootView(services: services)
            }
        #else
            RootView(services: services)
        #endif
    }

    #if DEBUG
        private static var debugShellRoutes: [Route] {
            guard let value = UserDefaults.standard.string(forKey: "debugShellRoute") else { return [] }
            if value == "storySearch" { return [.storySearch] }
            if value.hasPrefix("storyDetail:") { return [.storyDetail(storyId: String(value.dropFirst(12)))] }
            if value.hasPrefix("chatRoom:") { return [.chatRoom(chatId: String(value.dropFirst(9)))] }
            return []
        }
    #endif
}
