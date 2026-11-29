#if DEBUG
    import ManyakAnalytics
    import ManyakCommon
    import ManyakDesignSystem
    import Observation
    import SwiftUI

    /// 친구 초대와 초대 안내 시트 확인용 화면입니다. 출시 빌드에는 들어가지 않습니다.
    ///
    /// 요청은 보내지 않고 정한 결과를 돌려줍니다. 실행 인자 `-inviteScenario <이름>`으로 상태를 고릅니다.
    /// 이름은 `InviteScenario`의 원시 값입니다. 코드 `AB3XK9QZ`를 등록하면 성공하고 그 밖의 코드는 없는 코드입니다.
    public struct InvitePreview: View {
        @State private var isSheetPresented: Bool
        private let scenario: InviteScenario

        public init() {
            let scenario =
                InviteScenario(rawValue: UserDefaults.standard.string(forKey: "inviteScenario") ?? "") ?? .ready
            self.scenario = scenario
            _isSheetPresented = State(wrappedValue: scenario == .onboarding)
        }

        public var body: some View {
            NavigationStack {
                InviteScreen(
                    store: InviteStore(
                        requests: PreviewInviteRequests(scenario: scenario),
                        profiles: PreviewInviteProfiles(),
                        policy: PreviewInvitePolicy(),
                        analytics: PreviewInviteAnalytics(),
                        shareURL: URL(string: "https://manyak.app")
                    )
                )
            }
            .sheet(isPresented: $isSheetPresented) {
                InviteOnboardingSheet(
                    store: InviteOnboardingStore(
                        redeemer: InviteRedeemController(
                            api: PreviewInviteRequests(scenario: scenario),
                            profiles: PreviewInviteProfiles(),
                            analytics: PreviewInviteAnalytics(),
                            source: .onboarding
                        ),
                        onboarding: PreviewOnboardingRecord(),
                        policy: PreviewInvitePolicy(),
                        analytics: PreviewInviteAnalytics()
                    ),
                    onClose: { isSheetPresented = false }
                )
            }
        }
    }

    enum InviteScenario: String {
        /// 내 코드와 이번 달 보상 횟수를 받았습니다.
        case ready
        /// 내 코드를 받는 중입니다.
        case loading
        /// 내 코드를 받지 못했습니다.
        case failed
        /// 홈의 초대 안내 시트를 엽니다.
        case onboarding
    }

    private struct PreviewInviteRequests: InviteRequests {
        let scenario: InviteScenario

        func invite() async throws(CancellationError) -> DomainResult<InviteInfo> {
            switch scenario {
            case .loading:
                try? await Task.sleep(for: .seconds(3600))
                return .failure(.network)
            case .failed:
                try? await Task.sleep(for: .milliseconds(400))
                return .failure(.network)
            default:
                try? await Task.sleep(for: .milliseconds(300))
                return .success(InviteInfo(code: "AB3XK9QZ", monthlyRewardCount: 3, monthlyRewardLimit: 10))
            }
        }

        func redeem(_ code: String) async throws(CancellationError) -> DomainResult<InviteRedemption> {
            try? await Task.sleep(for: .seconds(1))
            return code == "AB3XK9QZ"
                ? .success(InviteRedemption(amount: 2_000))
                : .failure(.server(status: 404, code: "NOT_FOUND", requestId: nil))
        }
    }

    private struct PreviewInviteProfiles: InviteProfileRefreshing {
        func refresh() async throws(CancellationError) -> DomainResult<MemberProfile> {
            .failure(.network)
        }
    }

    @MainActor
    @Observable
    private final class PreviewInvitePolicy: CreditPolicyAccess {
        var policy: CreditPolicy? = CreditPolicy(
            signupReward: 3_000,
            inviteReward: 2_000,
            inviteMonthlyCap: 10,
            attendanceReward: 700,
            storyCreationCost: 100,
            chatImageCost: 50
        )
    }

    @MainActor
    private final class PreviewOnboardingRecord: InviteOnboardingRecording {
        func acknowledge() {}
    }

    private struct PreviewInviteAnalytics: AnalyticsTracking {
        func track(_ event: AnalyticsEvent) {}
    }
#endif
