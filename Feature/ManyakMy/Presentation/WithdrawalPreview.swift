#if DEBUG
    import ManyakAnalytics
    import ManyakCommon
    import SwiftUI

    /// 회원 탈퇴 확인용 화면입니다. 출시 빌드에는 들어가지 않습니다.
    ///
    /// 요청은 보내지 않습니다. 실행 인자 `-withdrawalScenario <succeeds|fails|pending>`으로 제출 결과를 고릅니다.
    /// 성공해도 세션을 끝내지 않고 잠긴 채 둡니다.
    public struct WithdrawalPreview: View {
        private let scenario = UserDefaults.standard.string(forKey: "withdrawalScenario") ?? "fails"

        public init() {}

        public var body: some View {
            NavigationStack {
                WithdrawalScreen(
                    store: WithdrawalStore(
                        requests: PreviewWithdrawal(scenario: scenario),
                        analytics: PreviewWithdrawalAnalytics(),
                        endSession: {}
                    )
                )
            }
        }
    }

    private struct PreviewWithdrawal: WithdrawalRequesting {
        let scenario: String

        func withdraw() async throws(CancellationError) -> DomainResult<Void> {
            if scenario == "pending" {
                try? await Task.sleep(for: .seconds(3600))
            }
            try? await Task.sleep(for: .seconds(1))
            return scenario == "succeeds" ? .success(()) : .failure(.network)
        }
    }

    private struct PreviewWithdrawalAnalytics: AnalyticsTracking {
        func track(_ event: AnalyticsEvent) {}
    }
#endif
