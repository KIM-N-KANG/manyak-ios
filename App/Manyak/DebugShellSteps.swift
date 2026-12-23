#if DEBUG
    import Foundation
    import ManyakNavigation

    /// 화면을 누를 도구 없이 Debug 셸에서 화면 이동과 탭 전환을 녹화하는 조작입니다. 출시 빌드에는 없습니다.
    ///
    /// 외부 진입(`-debugSteps`)은 회원 프로필이 도착해야 열리므로, 셸만 그릴 때는 라우터를 직접 움직입니다.
    /// `-debugShellSteps "push:notificationInbox,pop,tab:explore,push:storySearch"`처럼 쓰고 3초 뒤부터 2.5초 간격으로 실행합니다.
    /// 단계 간격은 `-debugShellStepSeconds 0.3`처럼 바꿀 수 있습니다(탭을 빠르게 연달아 바꾸는 확인).
    /// 화면 이름은 `-debugShellRoute`와 같습니다. `tab:`은 탭 바를 누른 것과 같아 이미 고른 탭이면 그 스택을 비웁니다.
    enum DebugShellSteps {
        @MainActor
        static func run(_ router: AppRouter) async {
            guard let steps = UserDefaults.standard.string(forKey: "debugShellSteps") else { return }
            try? await Task.sleep(for: .seconds(3))
            let stored = UserDefaults.standard.double(forKey: "debugShellStepSeconds")
            let interval = stored > 0 ? stored : 2.5
            for step in steps.split(separator: ",") {
                let tab = router.selectedTab
                if step == "pop" {
                    router.pop(in: tab)
                } else if step.hasPrefix("tab:"), let target = MainTab(rawValue: String(step.dropFirst(4))) {
                    router.select(target)
                } else if step.hasPrefix("push:"), let route = route(String(step.dropFirst(5))) {
                    router.push([route], in: tab)
                }
                try? await Task.sleep(for: .seconds(interval))
            }
        }

        /// `-debugShellRoute`와 `push:` 단계가 함께 쓰는 화면 이름입니다.
        static func route(_ value: String) -> Route? {
            if value == "storySearch" { return .storySearch }
            if value == "notificationInbox" { return .notificationInbox }
            if value == "notificationSettings" { return .notificationSettings }
            if value == "blockedAuthors" { return .blockedAuthors }
            if value.hasPrefix("storyDetail:") { return .storyDetail(storyId: String(value.dropFirst(12))) }
            if value.hasPrefix("chatRoom:") { return .chatRoom(chatId: String(value.dropFirst(9))) }
            return nil
        }
    }
#endif
