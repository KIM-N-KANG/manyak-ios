#if DEBUG
    import Foundation
    import ManyakAnalytics
    import ManyakCommon
    import ManyakReport

    /// 제작 탭 확인용 Store입니다. 서버와 기기 기록 없이 탭의 상태를 열어 캡처합니다. 출시 빌드에는 들어가지 않습니다.
    ///
    /// `-studioScenario`로 고릅니다. `loading`(기본)은 목록을 끝내 받지 않아 골격에 머물고, `list`는 표지 없는
    /// 내 스토리 여섯 개, `empty`는 빈 목록, `completing`은 내 스토리 앞에 완성 중 카드 하나를 둡니다.
    /// `cards`는 만들던 스토리, 검토 중과 반려 제출본과 내 스토리 세 개입니다. 삭제와 신고 요청은 진행 중 모양을
    /// 캡처하도록 끝나지 않습니다.
    /// `-createTutorialStage additional-info`를 함께 주면 완성 중 카드 위에 첫 진입 안내의 마지막 단계를 엽니다.
    /// 안내 기록은 기기에 읽거나 쓰지 않습니다.
    public enum StudioPreview {
        private enum Scenario: String {
            case loading, list, empty, completing, cards
        }

        @MainActor
        public static func makeStore() -> StudioStore {
            let scenario =
                UserDefaults.standard.string(forKey: "studioScenario").flatMap(Scenario.init(rawValue:)) ?? .loading
            let actions = PreviewStudioActions()
            return StudioStore(
                lists: PreviewStudioLists(scenario: scenario),
                progress: PreviewCreationProgress(scenario: scenario),
                options: StudioOptionServices(
                    deletion: actions,
                    reports: StoryReportSubmitter(
                        reports: actions,
                        analytics: PreviewStudioAnalytics(),
                        crashes: PreviewStudioAnalytics(),
                        showToast: { _ in }
                    )
                ),
                analytics: PreviewStudioAnalytics(),
                clock: PreviewStudioClock(),
                tutorial: UserDefaults.standard.string(forKey: "createTutorialStage").map {
                    PreviewTutorialProgress(finished: $0 == "none" ? nil : $0)
                }
            )
        }

        private static let date = Date(timeIntervalSince1970: 1_796_000_000)

        /// `-studioListDelay 1.5`처럼 주면 목록 응답을 그만큼 늦춰 서버를 기다리는 동안과 도착하는 순간을 녹화합니다.
        private static func networkDelay() async throws(CancellationError) {
            let seconds = UserDefaults.standard.double(forKey: "studioListDelay")
            guard seconds > 0 else { return }
            do { try await Task.sleep(for: .seconds(seconds)) } catch { throw CancellationError() }
        }
        private struct PreviewTutorialProgress: CreateTutorialProgress {
            let finished: String?
            func recordFinished(_ value: String) {}
        }

        private struct PreviewStudioLists: StudioLists {
            let scenario: Scenario

            func myStories() async throws(CancellationError) -> DomainResult<[StudioStory]> {
                switch scenario {
                case .loading:
                    return try await StudioPreview.never()
                case .empty:
                    return .success([])
                case .list, .completing, .cards:
                    try await StudioPreview.networkDelay()
                    return .success(
                        (1...(scenario == .cards ? 3 : 6)).map { index in
                            StudioStory(
                                id: "preview-\(index)",
                                title: "자정의 0호선 \(index)",
                                oneLineIntro: "막차가 끊긴 밤, 존재하지 않는 역에서 낯선 안내 방송이 들린다.",
                                genres: ["괴담", "미스터리"],
                                thumbnailURL: nil,
                                likeCount: index * 3,
                                turnCount: index * 12,
                                createdAt: StudioPreview.date,
                                visibility: index.isMultiple(of: 2) ? .private : .public
                            )
                        }
                    )
                }
            }

            func submissions() async throws(CancellationError) -> DomainResult<[StorySubmission]> {
                guard scenario == .cards else { return .success([]) }
                return .success([
                    StorySubmission(
                        id: "preview-pending",
                        status: .pending,
                        title: "검은 우산의 계절",
                        thumbnailURL: nil,
                        submittedAt: StudioPreview.date,
                        issueCount: 0,
                        hasImageError: false
                    ),
                    StorySubmission(
                        id: "preview-rejected",
                        status: .rejected,
                        title: "",
                        thumbnailURL: nil,
                        submittedAt: StudioPreview.date,
                        issueCount: 2,
                        hasImageError: false
                    ),
                ])
            }

            func deleteSubmission(id: String) async throws(CancellationError) -> DomainResult<Void> {
                try await StudioPreview.never()
            }
        }

        @MainActor
        private final class PreviewCreationProgress: CreationProgressAccess {
            let scenario: Scenario

            init(scenario: Scenario) {
                self.scenario = scenario
            }

            func drafts() async -> [CreationDraftSummary] {
                guard scenario == .cards else { return [] }
                return [
                    CreationDraftSummary(
                        draftId: "preview-draft",
                        stage: .keyword,
                        resumePoint: .keyword,
                        createdAt: StudioPreview.date,
                        onServer: false
                    )
                ]
            }

            func refreshDrafts() async -> Bool { true }
            func completionRequests() async -> [CompletionRequestSummary] {
                guard scenario == .completing else { return [] }
                let submitted = StudioPreview.date
                return [
                    CompletionRequestSummary(
                        requestId: "preview-request",
                        status: .completing,
                        submittedAt: submitted,
                        createdAt: submitted
                    )
                ]
            }
            func refreshCompletionRequests() async {}
            func discard(draftId: String, onServer: Bool) async -> Bool {
                (try? await StudioPreview.never()) ?? false
            }
            func deleteCompletionRequest(requestId: String) async -> Bool { false }
            func changes() -> AsyncStream<CreationProgressChange> { AsyncStream { _ in } }
        }

        private struct PreviewStudioActions: StoryDeletion, StoryReporting {
            func deleteStory(id: String) async throws(CancellationError) -> DomainResult<Void> {
                try await StudioPreview.never()
            }

            func report(_ submission: StoryReportSubmission) async throws(CancellationError) -> DomainResult<Void> {
                try await StudioPreview.never()
            }
        }

        private struct PreviewStudioAnalytics: AnalyticsTracking, CrashReporting {
            func track(_ event: AnalyticsEvent) {}
            func setCrashKeys(_ keys: CrashKeys) {}
            func recordNonFatal(_ error: DomainError) {}
        }

        private struct PreviewStudioClock: AppClock {
            func now() -> Date { Date() }
            func continuousNow() -> ContinuousClock.Instant { .now }
            func sleep(for duration: Duration) async throws(CancellationError) {
                do { try await Task.sleep(for: duration) } catch { throw CancellationError() }
            }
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
#endif
