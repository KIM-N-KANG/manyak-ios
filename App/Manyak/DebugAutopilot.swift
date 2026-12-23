#if DEBUG
    import Foundation
    import ManyakCommon
    import ManyakLegal
    import ManyakNavigation
    import ManyakNetwork

    /// 화면을 누를 도구 없이 시뮬레이터에서 흐름을 확인하는 Debug 전용 조작입니다. 출시 빌드에는 없습니다.
    ///
    /// 실행 인자 `-debugSteps "signIn,checkAll,submit"`의 조작을 2초 간격으로 차례로 실행합니다.
    /// `openLogin`은 로그인 화면만 띄웁니다. `signIn`은 로그인 화면을 띄운 뒤 카카오로 바로 부르므로 버튼의 진행 표시는
    /// 나타나지 않습니다.
    /// `tab<탭>`(예: `tabMy`)과 `open<화면>`(예: `openPersonaList`)은 외부 진입 보류 칸에 넣어 실제 라우터로 엽니다.
    /// `openLatestChat`은 회원의 가장 최근 채팅방을 엽니다. `expire`는 `-debugServer`에서 회원의 토큰을 만료시켜 앱을 쓰는
    /// 도중의 세션 종료를 만듭니다. 모르는 이름은 2초를 기다리기만 하므로 그 사이 화면을 손으로 열 수 있습니다.
    enum DebugAutopilot {
        @MainActor
        static func run(_ services: AppServices) async {
            guard let steps = UserDefaults.standard.string(forKey: "debugSteps") else { return }
            for step in steps.split(separator: ",") {
                try? await Task.sleep(for: .seconds(2))
                switch step {
                case "openLogin": services.access.requestLogin()
                case "signIn":
                    services.access.requestLogin()
                    // 덮개가 다 올라온 뒤에 로그인해야 실제로 누른 것처럼 덮개 위에 동의 시트가 뜹니다.
                    try? await Task.sleep(for: .seconds(1))
                    _ = try? await services.signIn.signIn(with: .kakao)
                case "signOut": await services.termination.signOut()
                case "retry": await services.termination.retryCleanup()
                case "openLatestChat": await openLatestChat(services)
                case "expire": await expire(services)
                default:
                    if let intent = consentIntents[step] {
                        services.consentStore.send(intent)
                    } else if let mode = themeModes[step] {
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

        /// 인증 요청 하나가 401과 재발급 거절을 받게 합니다. 실제 만료와 같은 길로 세션이 끝납니다. 다시 로그인할 수 있게 되돌립니다.
        @MainActor
        private static func expire(_ services: AppServices) async {
            let scenario = DebugServer.replaceScenario(with: .expired)
            _ = try? await services.authorizedClient.send(HTTPRequest(.get, "users/me/consents"))
            DebugServer.replaceScenario(with: scenario)
        }

        private static let consentIntents: [Substring: ConsentIntent] = [
            "checkAll": .toggleAll, "submit": .submit, "terms": .openDocument(.terms),
            "closeDocument": .closeDocument, "consentSignOut": .signOut, "consentRetry": .retry,
        ]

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
                "openBlockedAuthors": .blockedAuthors,
                "openWithdrawal": .withdrawal,
                "openFeedback": .feedback,
                "openLicenses": .openSourceLicenses,
                "openNotices": .noticeList,
                "openInbox": .notificationInbox,
                "openNotificationSettings": .notificationSettings,
                "openStory": .storyDetail(storyId: "debug-cover"),
                "openNotice": .noticeDetail(noticeId: "n1"),
                "openMissingNotice": .noticeDetail(noticeId: "gone"),
                "openCreditCharge": .creditCharge(initialTab: .purchase),
                "openCreditHistory": .creditCharge(initialTab: .history),
                "openCreateMethod": .createMethod,
                "openCreateKeyword": .createKeyword(draftId: "debug-draft", resume: nil),
            ]
            return routes[step].map { .stack([$0]) }
        }
    }
#endif
