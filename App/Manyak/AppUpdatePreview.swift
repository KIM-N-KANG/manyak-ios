#if DEBUG
    import Foundation
    import ManyakAuth
    import ManyakCommon
    import ManyakLogin
    import ManyakMy
    import Synchronization
    import SwiftUI

    /// 업데이트 창을 서버 정책 대신 정한 정책으로 띄웁니다. 실제 앱과 같은 `appUpdatePrompts`를 로그인 화면 위에 붙입니다.
    ///
    /// `-appUpdateScenario required`(기본), `requiredNoLink`, `recommended`로 고르고
    /// `-appUpdateOverSheet YES`면 아래에 시트를 연 채로 띄워 시트 위에도 덮이는지 봅니다.
    /// `requiredNoLink`에서 필수 화면의 버튼을 누르면 2초 동안 진행 표시를 둔 뒤 다시 읽기가 실패해
    /// 스토어를 열 수 없다는 토스트가 뜹니다.
    struct AppUpdatePreview: View {
        @State private var gate = AppUpdateGate(
            currentVersion: "1.0.0",
            policies: PreviewPolicies(policy: Self.scenarioPolicy),
            dismissals: PreviewDismissals(),
            clock: SystemClock(),
            updateRequired: AsyncStream { $0.finish() }
        )
        @State private var showsSheet = UserDefaults.standard.bool(forKey: "appUpdateOverSheet")

        var body: some View {
            LoginScreenDemo()
                .sheet(isPresented: $showsSheet) {
                    MyScreenPreview()
                }
                .appUpdatePrompts(gate, showsRecommendation: true)
                .task {
                    // 시트가 다 올라온 뒤에 띄웁니다.
                    try? await Task.sleep(for: .seconds(1))
                    await gate.check()
                }
        }

        private static var scenarioPolicy: AppVersionPolicy {
            let store = URL(string: "https://apps.apple.com/app/id0000000000")
            return switch UserDefaults.standard.string(forKey: "appUpdateScenario") {
            case "requiredNoLink":
                AppVersionPolicy(minimumVersion: AppVersion("1.0.1"), recommendedVersion: nil, storeURL: nil)
            case "recommended":
                AppVersionPolicy(minimumVersion: nil, recommendedVersion: AppVersion("1.1.0"), storeURL: store)
            default:
                AppVersionPolicy(minimumVersion: AppVersion("1.0.1"), recommendedVersion: nil, storeURL: store)
            }
        }
    }

    /// 첫 조회는 정한 정책을 바로 주고, 그 뒤 조회는 2초 기다렸다 네트워크 실패로 끝납니다.
    private final class PreviewPolicies: AppVersionPolicySource {
        private let policy: AppVersionPolicy
        private let calls = Mutex(0)

        init(policy: AppVersionPolicy) {
            self.policy = policy
        }

        func policy() async throws(CancellationError) -> DomainResult<AppVersionPolicy> {
            let call = calls.withLock { count in
                count += 1
                return count
            }
            guard call > 1 else { return .success(policy) }
            do {
                try await Task.sleep(for: .seconds(2))
            } catch {
                throw CancellationError()
            }
            return .failure(.network)
        }
    }

    private final class PreviewDismissals: AppUpdateDismissals {
        private let last = Mutex<AppUpdateDismissal?>(nil)

        func lastDismissal() -> AppUpdateDismissal? {
            last.withLock { $0 }
        }

        func record(_ dismissal: AppUpdateDismissal) {
            last.withLock { $0 = dismissal }
        }
    }
#endif
