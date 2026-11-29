#if DEBUG
    import Foundation

    /// 화면을 누를 도구 없이 시뮬레이터에서 흐름을 확인하는 Debug 전용 조작입니다. 출시 빌드에는 없습니다.
    ///
    /// 실행 인자 `-debugSteps "signIn,checkAll,submit"`의 조작을 2초 간격으로 차례로 실행합니다.
    /// 로그인은 로그인 화면을 거치지 않고 카카오로 바로 부르므로 버튼의 진행 표시는 나타나지 않습니다.
    enum DebugAutopilot {
        @MainActor
        static func run(_ services: AppServices) async {
            guard let steps = UserDefaults.standard.string(forKey: "debugSteps") else { return }
            for step in steps.split(separator: ",") {
                try? await Task.sleep(for: .seconds(2))
                switch step {
                case "signIn": _ = try? await services.signIn.signIn(with: .kakao)
                case "checkAll": services.consentStore.send(.toggleAll)
                case "submit": services.consentStore.send(.submit)
                case "terms": services.consentStore.send(.openDocument(.terms))
                case "closeDocument": services.consentStore.send(.closeDocument)
                case "consentSignOut": services.consentStore.send(.signOut)
                case "consentRetry": services.consentStore.send(.retry)
                case "signOut": await services.termination.signOut()
                case "retry": await services.termination.retryCleanup()
                case "themeSystem": services.themeModes.setThemeMode(.system)
                case "themeLight": services.themeModes.setThemeMode(.light)
                case "themeDark": services.themeModes.setThemeMode(.dark)
                default: break
                }
            }
        }
    }
#endif
