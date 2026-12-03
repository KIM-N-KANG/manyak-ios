#if DEBUG
    import Foundation
    import ManyakAnalytics
    import ManyakCommon
    import ManyakReport

    /// 채팅 목록 확인용 Store입니다. 서버 없이 목록의 상태를 열어 캡처합니다. 출시 빌드에는 들어가지 않습니다.
    ///
    /// `-chatListScenario`로 고릅니다. `list`(기본)는 표지, 삭제된 스토리, 0턴과 큰 턴 수가 섞인 카드, `loading`은
    /// 끝내 받지 않아 골격, `empty`는 빈 목록, `failed`는 첫 조회 실패입니다. `-chatListRefreshFails YES`면 두 번째
    /// 조회부터 실패해 당겨 새로고침의 토스트를 봅니다. `list`는 `-previewLoadDelay`만큼 늦게 받습니다.
    public enum ChatListPreview {
        private enum Scenario: String {
            case list, loading, empty, failed
        }

        @MainActor
        public static func makeStore() -> ChatListStore {
            let defaults = UserDefaults.standard
            let scenario = defaults.string(forKey: "chatListScenario").flatMap(Scenario.init(rawValue:)) ?? .list
            return ChatListStore(
                source: PreviewChatList(
                    scenario: scenario,
                    refreshFails: defaults.bool(forKey: "chatListRefreshFails")
                ),
                changes: PreviewChatListChanges(),
                options: ChatListOptionServices(
                    actions: PreviewChatListActions(),
                    reports: StoryReportSubmitter(
                        reports: PreviewChatListActions(),
                        analytics: PreviewChatListAnalytics(),
                        crashes: PreviewChatListAnalytics(),
                        showToast: { _ in }
                    ),
                    webURL: URL(string: "https://manyak.app")
                ),
                analytics: PreviewChatListAnalytics(),
                clock: SystemClock()
            )
        }

        static let chats: [ChatSummary] = {
            let now = Date()
            let cover = URL(
                string: "https://dev-cdn.manyak.app/thumbnails/originals/"
                    + "cca6358a-0ef3-4709-88d1-100b9faeeca8_6af3bd83.webp"
            )
            return [
                ChatSummary(
                    id: "preview-1",
                    storyId: "story-1",
                    storyTitle: "자정의 0호선",
                    thumbnailURL: cover,
                    lastStoryPreview: "막차가 끊긴 밤, 존재하지 않는 역에서 낯선 안내 방송이 들렸다. 문이 열리자 차가운 바람이 밀려 들어왔다.",
                    turnCount: 12,
                    updatedAt: now.addingTimeInterval(-90)
                ),
                ChatSummary(
                    id: "preview-2",
                    storyId: "story-2",
                    storyTitle: "호아킨 아카데미의 무속성 신입생",
                    thumbnailURL: nil,
                    lastStoryPreview: nil,
                    turnCount: 0,
                    updatedAt: now.addingTimeInterval(-3 * 3600)
                ),
                ChatSummary(
                    id: "preview-3",
                    storyId: nil,
                    storyTitle: nil,
                    thumbnailURL: nil,
                    lastStoryPreview: "검사장은 한순간 숨소리조차 사라진 듯 조용해졌다.",
                    turnCount: 1284,
                    updatedAt: now.addingTimeInterval(-26 * 3600)
                ),
                ChatSummary(
                    id: "preview-4",
                    storyId: "story-4",
                    storyTitle: "왕좌를 되찾는 마지막 밤",
                    thumbnailURL: nil,
                    lastStoryPreview: "성문 너머로 횃불이 하나둘 꺼져 갔다.",
                    turnCount: 3,
                    updatedAt: now.addingTimeInterval(-10 * 86400)
                ),
            ]
        }()

        private actor PreviewChatList: ChatListSource {
            let scenario: Scenario
            let refreshFails: Bool
            private var calls = 0

            init(scenario: Scenario, refreshFails: Bool) {
                self.scenario = scenario
                self.refreshFails = refreshFails
            }

            func myChats() async throws(CancellationError) -> DomainResult<[ChatSummary]> {
                calls += 1
                switch scenario {
                case .loading:
                    do { try await Task.sleep(for: .seconds(3600)) } catch { throw CancellationError() }
                    return .success([])
                case .empty:
                    return .success([])
                case .failed:
                    return .failure(.network)
                case .list:
                    try await debugPreviewLoadDelay()
                    if refreshFails && calls > 1 { return .failure(.network) }
                    return .success(ChatListPreview.chats)
                }
            }
        }

        private struct PreviewChatListChanges: ChatListChangeObserving {
            func changes() -> AsyncStream<Void> { AsyncStream { _ in } }
        }

        private struct PreviewChatListAnalytics: AnalyticsTracking, CrashReporting {
            func track(_ event: AnalyticsEvent) {}
            func setCrashKeys(_ keys: CrashKeys) {}
            func recordNonFatal(_ error: DomainError) {}
        }

        /// 카드 옵션의 서버 요청입니다. 진행 중 모양을 캡처하도록 끝나지 않습니다.
        private struct PreviewChatListActions: ChatMenuActions, StoryReporting {
            func deleteChat(id: String) async throws(CancellationError) -> DomainResult<Void> {
                try await Self.never()
            }

            func createShare(chatId: String) async throws(CancellationError) -> DomainResult<String> {
                try await Self.never()
            }

            func forkChat(chatId: String, turnId: Int64) async throws(CancellationError) -> DomainResult<String> {
                try await Self.never()
            }

            func report(_ submission: StoryReportSubmission) async throws(CancellationError) -> DomainResult<Void> {
                try await Self.never()
            }

            private static func never<Value>() async throws(CancellationError) -> Value {
                do {
                    try await Task.sleep(for: .seconds(3600))
                } catch {
                    throw CancellationError()
                }
                throw CancellationError()
            }
        }
    }
#endif
