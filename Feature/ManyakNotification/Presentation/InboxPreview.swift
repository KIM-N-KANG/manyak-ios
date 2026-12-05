#if DEBUG
    import ManyakAnalytics
    import ManyakCommon
    import SwiftUI

    /// 알림함 확인용 화면입니다. 서버 없이 첫 페이지를 받는 중인 알림함을 하위 화면 막대와 함께 띄웁니다.
    /// `-inboxScenario list`면 안 읽은 알림 세 건을 받은 목록이고 `-previewLoadDelay`만큼 늦게 받습니다.
    /// `long`이면 같은 알림을 스무 건 받아 목록을 스크롤해 볼 수 있습니다.
    /// `activityAfterNews`면 소식 세 건을 받은 뒤 활동으로 바꿔 활동 스무 건을 받습니다. 소식은 맨 위에 둔 채 활동 목록만
    /// 골격에서 목록으로 바뀌는 경로라, `-previewLoadDelay`와 함께 열어 활동을 스크롤하면 막대 받침이 보여야 합니다.
    /// 출시 빌드에는 들어가지 않습니다.
    public struct InboxPreview: View {
        @State private var path = [0]
        @State private var store = InboxStore(
            requests: Self.requests,
            counter: NotificationUnreadCounter(requests: Self.requests),
            analytics: PreviewAnalytics(),
            clock: SystemClock()
        )

        public init() {}

        public var body: some View {
            NavigationStack(path: $path) {
                Color.clear
                    .navigationDestination(for: Int.self) { _ in
                        InboxScreen(store: store, onNavigate: { _ in }, onOpenSettings: {})
                            .toolbarRole(.editor)
                    }
            }
            .task {
                guard Self.scenario == "activityAfterNews" else { return }
                // 소식을 다 받은 뒤 활동을 처음 열어, 활동 목록이 골격에서 목록으로 바뀌는 경로를 지나게 합니다.
                for await loaded in Observations({ store.state.page(.news).load == .loaded }) where loaded {
                    break
                }
                store.send(.select(.activity))
            }
        }

        private static var scenario: String? {
            UserDefaults.standard.string(forKey: "inboxScenario")
        }

        private static var requests: any InboxRequesting {
            switch scenario {
            case "list": ListedInbox(counts: [.news: 3, .activity: 3])
            case "long": ListedInbox(counts: [.news: 20, .activity: 20])
            case "activityAfterNews": ListedInbox(counts: [.news: 3, .activity: 20])
            default: PendingInbox()
            }
        }
    }

    /// 분류마다 안 읽은 알림 `counts`건을 바로 돌려주는 알림함 요청입니다. 읽음 요청은 성공합니다.
    private struct ListedInbox: InboxRequesting {
        let counts: [NotificationCategory: Int]

        func page(
            _ category: NotificationCategory,
            after cursor: String?
        ) async throws(CancellationError) -> DomainResult<InboxPage> {
            try await debugPreviewLoadDelay()
            let titles = ["새 스토리가 공개됐어요", "이번 주말까지 매일 출석하면 이프를 두 배로 드리는 이벤트가 열렸어요", "점검 안내"]
            let items = (0..<(counts[category] ?? 0)).map { index in
                InboxNotification(
                    id: "\(category.rawValue)-\(index)",
                    category: category,
                    type: "NOTICE",
                    title: titles[index % titles.count],
                    body: "확인용 알림 본문입니다.",
                    deepLink: nil,
                    storyId: nil,
                    noticeId: nil,
                    noticeTag: nil,
                    createdAt: Date().addingTimeInterval(Double(-3600 * (index + 1))),
                    isRead: false
                )
            }
            return .success(InboxPage(items: items, nextCursor: nil))
        }

        func unreadCount() async throws(CancellationError) -> DomainResult<UnreadCount> {
            .success(UnreadCount(total: 6, news: 3, activity: 3))
        }

        func markRead(_ id: String) async throws(CancellationError) -> DomainResult<Void> {
            .success(())
        }

        func markAllRead() async throws(CancellationError) -> DomainResult<Void> {
            .success(())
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
