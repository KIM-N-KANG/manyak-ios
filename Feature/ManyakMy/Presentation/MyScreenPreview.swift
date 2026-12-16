#if DEBUG
    import ManyakAnalytics
    import ManyakCommon
    import ManyakNavigation
    import Observation
    import SwiftUI
    import Synchronization

    /// 마이 탭 루트 확인용 화면입니다. 앱 셸과 라우터가 생기기 전까지 실제 마이 Store로 화면을 띄워 봅니다.
    /// 출시 빌드에는 들어가지 않습니다.
    ///
    /// 요청은 보내지 않고 정한 결과를 돌려줍니다. 실행 인자 `-myScenario <이름>`으로 상태를 고릅니다.
    /// 이름은 `MyScenario`의 원시 값입니다. 머리글과 하위 화면 이동은 셸과 라우터가 생긴 뒤 붙습니다.
    /// 프로필은 `-previewLoadDelay`만큼 늦게 받습니다.
    public struct MyScreenPreview: View {
        @State private var store: MyStore?
        @State private var scenario = MyScenario.googleOnly

        public init() {}

        public var body: some View {
            NavigationStack {
                if let store {
                    MyScreen(store: store, hasNewNotice: scenario == .newNotice, onLogin: {}, onNavigate: { _ in })
                }
            }
            .task {
                guard store == nil else { return }
                let name = UserDefaults.standard.string(forKey: "myScenario") ?? ""
                scenario = MyScenario(rawValue: name) ?? .googleOnly
                store = MyStore(
                    source: PreviewProfiles(scenario: scenario),
                    linker: PreviewLinker(),
                    themes: PreviewThemes(),
                    policy: PreviewPolicy(inviteReward: scenario == .unknownPolicy ? nil : 2_000),
                    analytics: PreviewAnalytics(),
                    appVersion: "1.0.0",
                    isMember: { [scenario] in scenario != .guest },
                    signOut: { try? await Task.sleep(for: .seconds(3600)) }
                )
                if scenario == .loggingOut {
                    try? await Task.sleep(for: .milliseconds(500))
                    store?.send(.logout)
                }
            }
        }
    }

    enum MyScenario: String {
        /// 로그인하지 않았습니다.
        case guest
        /// Google로 가입했고 카카오와 Apple은 연동하지 않았습니다.
        case googleOnly
        /// Google과 카카오를 연동했고 Apple 점선 버튼만 남았습니다.
        case bothLinked
        /// 세 제공자를 모두 연동했습니다. 점선 버튼이 없습니다.
        case allLinked
        /// Apple로 가입했고 Google과 카카오는 연동하지 않았습니다.
        case appleOnly
        /// 닉네임이 길어 말줄임하고 꺾쇠는 남습니다.
        case longNickname
        /// 받아 둔 프로필 없이 첫 조회 중입니다.
        case loading
        /// 받아 둔 프로필 없이 첫 조회가 실패했습니다.
        case failed
        /// 공지사항에 새 공지 배지가 있습니다.
        case newNotice
        /// 정책을 받지 못해 초대 보상 자리에 자리표시가 있습니다.
        case unknownPolicy
        /// 로그아웃 중입니다.
        case loggingOut
    }

    @MainActor
    @Observable
    private final class PreviewProfiles: MemberProfileSource {
        private(set) var profile: MemberProfile?
        private(set) var isRefreshing = false
        private(set) var lastRefreshFailed = false
        private let scenario: MyScenario

        init(scenario: MyScenario) {
            self.scenario = scenario
        }

        func refresh() async throws(CancellationError) -> DomainResult<MemberProfile> {
            isRefreshing = true
            defer { isRefreshing = false }
            switch scenario {
            case .loading:
                try? await Task.sleep(for: .seconds(3600))
                return .failure(.network)
            case .failed:
                try? await Task.sleep(for: .milliseconds(600))
                lastRefreshFailed = true
                return .failure(.network)
            default:
                try await debugPreviewLoadDelay()
                let profile = Self.profile(for: scenario)
                self.profile = profile
                return .success(profile)
            }
        }

        func refreshForDisplay() async throws(CancellationError) -> DomainResult<MemberProfile>? {
            try await refresh()
        }

        private static func linkedProviders(for scenario: MyScenario) -> [AuthProvider] {
            switch scenario {
            case .bothLinked: [.google, .kakao]
            case .allLinked: AuthProvider.allCases
            case .appleOnly: [.apple]
            default: [.google]
            }
        }

        private static func profile(for scenario: MyScenario) -> MemberProfile {
            MemberProfile(
                id: "preview",
                nickname: scenario == .longNickname ? "아주긴닉네임을가진이야기꾼마냑회원님" : "이야기꾼",
                profileImageURL: nil,
                profileThumbnail: nil,
                linkedProviders: linkedProviders(for: scenario),
                creditBalance: 12_500,
                attendedToday: false
            )
        }
    }

    @MainActor
    @Observable
    private final class PreviewPolicy: CreditPolicyAccess {
        let policy: CreditPolicy?

        init(inviteReward: Int?) {
            policy = inviteReward.map {
                CreditPolicy(
                    signupReward: 3_000,
                    inviteReward: $0,
                    inviteMonthlyCap: 10,
                    attendanceReward: 700,
                    storyCreationCost: 100,
                    chatImageCost: 0
                )
            }
        }
    }

    private struct PreviewAnalytics: AnalyticsTracking {
        func track(_ event: AnalyticsEvent) {}
    }

    /// 확인 화면에서는 저장하지 않고 메모리에서만 돕니다. 흐름은 메인 밖에서도 열리므로 잠급니다.
    private final class PreviewThemes: ThemeModeAccess {
        private struct Box {
            var mode = ThemeMode.system
            var continuations: [AsyncStream<ThemeMode>.Continuation] = []
        }

        private let box = Mutex(Box())

        var themeMode: ThemeMode { box.withLock { $0.mode } }

        func setThemeMode(_ mode: ThemeMode) {
            let continuations = box.withLock {
                $0.mode = mode
                return $0.continuations
            }
            for continuation in continuations {
                continuation.yield(mode)
            }
        }

        func themeModes() -> AsyncStream<ThemeMode> {
            let (stream, continuation) = AsyncStream.makeStream(of: ThemeMode.self)
            let mode = box.withLock {
                $0.continuations.append(continuation)
                return $0.mode
            }
            continuation.yield(mode)
            return stream
        }
    }

    private struct PreviewLinker: AccountLinking {
        func link(current: AuthProvider, target: AuthProvider) async throws(CancellationError) -> DomainResult<Void> {
            try? await Task.sleep(for: .seconds(1))
            return .success(())
        }
    }
#endif
