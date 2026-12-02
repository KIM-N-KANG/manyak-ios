#if DEBUG
    import Foundation
    import ManyakCommon
    import ManyakNavigation
    import ManyakNetwork

    /// 화면을 누를 도구 없이 시뮬레이터에서 흐름을 확인하는 Debug 전용 조작입니다. 출시 빌드에는 없습니다.
    ///
    /// 실행 인자 `-debugSteps "signIn,checkAll,submit"`의 조작을 2초 간격으로 차례로 실행합니다.
    /// 로그인은 로그인 화면을 거치지 않고 카카오로 바로 부르므로 버튼의 진행 표시는 나타나지 않습니다.
    /// `tab<탭>`(예: `tabMy`)과 `open<화면>`(예: `openPersonaList`)은 외부 진입 보류 칸에 넣어 실제 라우터로 엽니다.
    /// `openLatestChat`은 회원의 가장 최근 채팅방을 엽니다.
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
                case "openLatestChat": await openLatestChat(services)
                default:
                    if let mode = themeModes[step] {
                        services.themeModes.setThemeMode(mode)
                    } else if let destination = destination(for: step) {
                        services.entries.receive(.appLink(destination))
                    }
                }
            }
        }

        /// 로그인한 회원의 가장 최근 채팅방을 엽니다. 채팅 ID를 몰라도 실제 계정의 채팅방을 캡처할 때 씁니다.
        @MainActor
        private static func openLatestChat(_ services: AppServices) async {
            struct Summary: Decodable, Sendable {
                let id: String
            }
            let request = HTTPRequest(.get, "users/me/chats", query: [URLQueryItem(name: "limit", value: "1")])
            guard
                case .success(let chats) = try? await services.authorizedClient.send(request, decoding: [Summary].self),
                let latest = chats.first
            else { return }
            services.entries.receive(.appLink(.stack([.chatRoom(chatId: latest.id)])))
        }

        private static let themeModes: [Substring: ThemeMode] = [
            "themeSystem": .system, "themeLight": .light, "themeDark": .dark,
        ]

        private static func destination(for step: Substring) -> EntryDestination? {
            if step.hasPrefix("tab"), let tab = MainTab(rawValue: step.dropFirst(3).lowercased()) {
                return .tab(tab)
            }
            let routes: [Substring: Route] = [
                "openProfileEdit": .profileEdit,
                "openPersonaList": .personaList,
                "openPersonaCreate": .personaCreate(originStoryId: nil),
                "openInvite": .invite,
                "openWithdrawal": .withdrawal,
                "openFeedback": .feedback,
                "openLicenses": .openSourceLicenses,
                "openNotices": .noticeList,
                "openInbox": .notificationInbox,
                "openNotificationSettings": .notificationSettings,
                "openNotice": .noticeDetail(noticeId: "n1"),
                "openMissingNotice": .noticeDetail(noticeId: "gone"),
                "openCreditCharge": .creditCharge(initialTab: .freeCharge),
                "openCreditHistory": .creditCharge(initialTab: .history),
                "openCreateMethod": .createMethod,
                "openCreateKeyword": .createKeyword(draftId: "debug-draft", resume: false),
            ]
            return routes[step].map { .stack([$0]) }
        }
    }
#endif
