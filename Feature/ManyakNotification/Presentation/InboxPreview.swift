#if DEBUG
    import ManyakAnalytics
    import ManyakCommon
    import SwiftUI

    /// 알림함 확인용 화면입니다. 서버 없이 첫 페이지를 받는 중인 알림함을 하위 화면 막대와 함께 띄웁니다.
    /// 출시 빌드에는 들어가지 않습니다.
    public struct InboxPreview: View {
        @State private var path = [0]

        public init() {}

        public var body: some View {
            NavigationStack(path: $path) {
                Color.clear
                    .navigationDestination(for: Int.self) { _ in
                        InboxScreen(
                            store: InboxStore(
                                requests: PendingInbox(),
                                counter: NotificationUnreadCounter(requests: PendingInbox()),
                                analytics: PreviewAnalytics(),
                                clock: SystemClock()
                            ),
                            onNavigate: { _ in },
                            onOpenSettings: {}
                        )
                        .toolbarRole(.editor)
                    }
            }
        }
    }

    /// 응답하지 않는 알림함 요청입니다. 골격이 계속 보입니다.
    private struct PendingInbox: InboxRequesting {
        func page(
            _ category: NotificationCategory,
            after cursor: String?
        ) async throws(CancellationError) -> DomainResult<InboxPage> {
            try await pending()
        }

        func unreadCount() async throws(CancellationError) -> DomainResult<UnreadCount> {
            try await pending()
        }

        func markRead(_ id: String) async throws(CancellationError) -> DomainResult<Void> {
            try await pending()
        }

        func markAllRead() async throws(CancellationError) -> DomainResult<Void> {
            try await pending()
        }

        private func pending<T>() async throws(CancellationError) -> T {
            do {
                try await Task.sleep(for: .seconds(86_400))
            } catch {
                throw CancellationError()
            }
            throw CancellationError()
        }
    }

    private struct PreviewAnalytics: AnalyticsTracking {
        func track(_ event: AnalyticsEvent) {}
    }
#endif
