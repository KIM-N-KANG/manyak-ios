#if DEBUG
    import ManyakCommon
    import SwiftUI

    /// 알림 설정 확인용 화면입니다. 서버와 기기 권한 없이 설정을 하위 화면 막대와 함께 띄웁니다. 출시 빌드에는 들어가지 않습니다.
    ///
    /// 설정은 `-previewLoadDelay`만큼 늦게 받고 큰 값을 주면 골격에 머뭅니다. 기기 알림은 허용입니다.
    /// `-notificationSettingsMarketing YES`면 광고 알림이 켜져 야간 알림 줄까지 보입니다. 저장 요청은 끝나지 않습니다.
    public struct NotificationSettingsPreview: View {
        @State private var path = [0]

        public init() {}

        public var body: some View {
            NavigationStack(path: $path) {
                Color.clear
                    .navigationDestination(for: Int.self) { _ in
                        NotificationSettingsScreen(
                            store: NotificationSettingsStore(
                                requests: PreviewPushSettings(),
                                authorizer: PreviewAuthorizer(),
                                clock: SystemClock()
                            )
                        )
                    }
            }
        }
    }

    private struct PreviewPushSettings: PushSettingsRequesting {
        func settings() async throws(CancellationError) -> DomainResult<PushSettings> {
            try await debugPreviewLoadDelay()
            let marketing = UserDefaults.standard.bool(forKey: "notificationSettingsMarketing")
            return .success(PushSettings(servicePush: true, marketingPush: marketing, marketingNightPush: false))
        }

        func save(_ settings: PushSettings) async throws(CancellationError) -> DomainResult<PushSettings> {
            do {
                try await Task.sleep(for: .seconds(86_400))
            } catch {
                throw CancellationError()
            }
            return .success(settings)
        }
    }

    private struct PreviewAuthorizer: NotificationAuthorizing {
        func authorization() async -> NotificationAuthorization { .authorized }
        func requestAuthorization() async -> Bool { true }
    }
#endif
