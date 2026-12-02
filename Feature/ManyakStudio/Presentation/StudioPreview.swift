#if DEBUG
    import Foundation
    import ManyakAnalytics
    import ManyakCommon

    /// 제작 탭 확인용 Store입니다. 서버와 기기 기록 없이 탭의 상태를 열어 캡처합니다. 출시 빌드에는 들어가지 않습니다.
    ///
    /// `-studioScenario`로 고릅니다. `loading`(기본)은 목록을 끝내 받지 않아 골격에 머물고, `list`는 표지 없는
    /// 내 스토리 여섯 개, `empty`는 빈 목록입니다.
    public enum StudioPreview {
        private enum Scenario: String {
            case loading, list, empty
        }

        @MainActor
        public static func makeStore() -> StudioStore {
            let scenario =
                UserDefaults.standard.string(forKey: "studioScenario").flatMap(Scenario.init(rawValue:)) ?? .loading
            return StudioStore(
                lists: PreviewStudioLists(scenario: scenario),
                progress: PreviewCreationProgress(),
                analytics: PreviewStudioAnalytics(),
                clock: PreviewStudioClock()
            )
        }

        private struct PreviewStudioLists: StudioLists {
            let scenario: Scenario

            func myStories() async throws(CancellationError) -> DomainResult<[StudioStory]> {
                switch scenario {
                case .loading:
                    do { try await Task.sleep(for: .seconds(3600)) } catch { throw CancellationError() }
                    return .success([])
                case .empty:
                    return .success([])
                case .list:
                    return .success(
                        (1...6).map { index in
                            StudioStory(
                                id: "preview-\(index)",
                                title: "자정의 0호선 \(index)",
                                oneLineIntro: "막차가 끊긴 밤, 존재하지 않는 역에서 낯선 안내 방송이 들린다.",
                                genres: ["괴담", "미스터리"],
                                thumbnailURL: nil,
                                likeCount: index * 3,
                                turnCount: index * 12,
                                createdAt: Date(timeIntervalSince1970: 1_796_000_000),
                                visibility: index.isMultiple(of: 2) ? .private : .public
                            )
                        }
                    )
                }
            }

            func submissions() async throws(CancellationError) -> DomainResult<[StorySubmission]> {
                .success([])
            }
        }

        @MainActor
        private final class PreviewCreationProgress: CreationProgressAccess {
            func drafts() async -> [CreationDraftSummary] { [] }
            func refreshDrafts() async -> Bool { true }
            func completionRequests() async -> [CompletionRequestSummary] { [] }
            func refreshCompletionRequests() async {}
            func discard(draftId: String, onServer: Bool) async -> Bool { false }
            func deleteCompletionRequest(requestId: String) async -> Bool { false }
            func changes() -> AsyncStream<CreationProgressChange> { AsyncStream { _ in } }
        }

        private struct PreviewStudioAnalytics: AnalyticsTracking {
            func track(_ event: AnalyticsEvent) {}
        }

        private struct PreviewStudioClock: AppClock {
            func now() -> Date { Date() }
            func continuousNow() -> ContinuousClock.Instant { .now }
            func sleep(for duration: Duration) async throws(CancellationError) {
                do { try await Task.sleep(for: duration) } catch { throw CancellationError() }
            }
        }
    }
#endif
