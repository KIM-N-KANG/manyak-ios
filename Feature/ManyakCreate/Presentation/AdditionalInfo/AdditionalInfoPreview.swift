#if DEBUG
    import Foundation
    import ManyakAnalytics
    import ManyakCommon
    import Observation
    import SwiftUI

    /// 추가 정보 단계 확인용 화면입니다. 서버와 이프 없이 단계의 상태를 열어 캡처합니다. 출시 빌드에는 들어가지 않습니다.
    ///
    /// `-additionalInfoScenario`로 고릅니다.
    /// - `empty`(기본): 처음 들어온 상태. 빈 입력 한 행, 화풍 미선택, 공개.
    /// - `filled`: 추천 하나와 입력 세 행, 화풍과 비공개를 고른 상태.
    /// - `full`: 입력 열 행(추가 버튼 비활성).
    /// - `required`: 화풍 없이 완성을 눌러 안내가 보이는 상태.
    /// - `reselect`: 입력이 있는 채 다시 선택하기를 눌러 확인 알림창이 뜬 상태.
    /// - `artStylesLoading`, `artStylesFailed`: 화풍 목록을 받는 중, 받지 못함.
    /// - `restore`: 세션이 비어 기기 기록에서 채운 상태.
    ///
    /// 보조: `-additionalInfoCost free|paid|unknown`(기본 free).
    public struct AdditionalInfoPreview: View {
        private enum Scenario: String {
            case empty, filled, full, required, reselect, artStylesLoading, artStylesFailed, restore
        }

        @State private var store: AdditionalInfoStore
        private let scenario: Scenario

        public init() {
            let defaults = UserDefaults.standard
            let scenario =
                defaults.string(forKey: "additionalInfoScenario").flatMap(Scenario.init(rawValue:)) ?? .empty
            self.scenario = scenario
            let sessions = SimpleCreationSessions()
            sessions.open(draftId: PreviewData.draftId)
            let records = PreviewRecords()
            let result = StorylineSessionResult(
                generation: PreviewData.generation,
                command: PreviewData.command,
                progress: Self.progress(for: scenario)
            )
            if scenario == .restore {
                records.record = .result(
                    result.generation,
                    command: result.command,
                    progress: result.progress,
                    serverDraftVersion: 0
                )
            } else {
                sessions.updateStorylines(result, draftId: PreviewData.draftId)
            }
            let cost = defaults.string(forKey: "additionalInfoCost") ?? "free"
            _store = State(
                wrappedValue: AdditionalInfoStore(
                    draftId: PreviewData.draftId,
                    storylineIndex: 0,
                    records: records,
                    artStyles: PreviewArtStyles(
                        mode: scenario == .artStylesLoading ? .hold : scenario == .artStylesFailed ? .fail : .load
                    ),
                    sessions: sessions,
                    policy: PreviewPolicy(cost == "unknown" ? nil : PreviewData.policy),
                    trials: PreviewTrials(isFree: cost == "free"),
                    analytics: PreviewAnalytics()
                )
            )
        }

        private static func progress(for scenario: Scenario) -> CreationProgress {
            switch scenario {
            case .filled:
                CreationProgress(
                    selectedStorylineIndex: 0,
                    additionalInfoInputs: ["배경은 비 오는 서울로 해줘", "", "마지막은 열린 결말로 마무리해줘"],
                    selectedRecommendations: ["도윤의 과거를 더 자세히 그려줘"],
                    artStyle: "WEBTOON",
                    visibility: "PRIVATE"
                )
            case .full:
                CreationProgress(
                    selectedStorylineIndex: 0,
                    additionalInfoInputs: (1...10).map { "추가 정보 \($0)번째 줄" },
                    artStyle: "ANIME"
                )
            case .reselect:
                CreationProgress(selectedStorylineIndex: 0, additionalInfoInputs: ["배경은 비 오는 서울로 해줘"])
            default:
                CreationProgress(selectedStorylineIndex: 0)
            }
        }

        public var body: some View {
            NavigationStack {
                AdditionalInfoScreen(store: store, onReturnToStoryline: {}, onComplete: { _ in }, onClose: {})
            }
            .task {
                try? await Task.sleep(for: .seconds(1))
                switch scenario {
                case .required: store.send(.complete)
                case .reselect: store.send(.reselect)
                default: break
                }
            }
        }
    }

    private enum PreviewData {
        static let draftId = "preview-draft"
        static let command = StorylineGenerationCommand(
            requestId: "preview-request",
            genreTagIds: [1],
            protagonist: .init(name: "서린", gender: .female, featureTagIds: [101], customTags: []),
            supportingCharacters: []
        )
        static let generation = StorylineGeneration(
            simpleCreationId: 42,
            storylines: [
                .init(
                    id: 1,
                    storyline: "막차가 끊긴 밤, 서린은 아무도 없는 역에서 *낯선 안내 방송*을 듣는다. "
                        + "방송은 매일 밤 같은 시각, 존재하지 않는 **0호선**의 도착을 알린다. "
                        + "기억을 잃은 채 깨어난 서린은 열차에 오르는 사람들 사이에서 자신을 아는 듯한 남자, 도윤을 만난다.",
                    recommendedInfos: [
                        .init(id: 1, text: "도윤의 과거를 더 자세히 그려줘"),
                        .init(id: 2, text: "0호선의 비밀이 마지막에 밝혀지도록 해줘"),
                        .init(id: 3, text: "서린이 잃어버린 기억의 단서를 역 곳곳에 숨겨줘"),
                    ]
                )
            ]
        )
        static let artStyles: [ArtStyle] = [
            .init(code: "NONE", name: "없음", previewImageURL: nil),
            .init(code: "ANIME", name: "애니메이션", previewImageURL: url("ANIME")),
            .init(code: "SEMI_REAL", name: "반실사", previewImageURL: url("SEMI_REAL")),
            .init(code: "LIGHT_NOVEL", name: "라노벨", previewImageURL: url("LIGHT_NOVEL")),
            .init(code: "CINEMATIC", name: "시네마틱", previewImageURL: url("CINEMATIC")),
            .init(code: "WEBTOON", name: "웹툰", previewImageURL: url("WEBTOON")),
        ]
        static let policy = CreditPolicy(
            signupReward: 3_000,
            inviteReward: 1_000,
            inviteMonthlyCap: 10,
            attendanceReward: 700,
            storyCreationCost: 1_500,
            chatImageCost: 0
        )

        static func url(_ code: String) -> URL? {
            URL(string: "https://cdn.manyak.app/art-styles/\(code).webp")
        }
    }

    @MainActor
    private final class PreviewRecords: StorylineRecords {
        var record: StorylineRecord?

        func storylineRecord(draftId: String) async -> StorylineRecord? { record }
        func saveGenerating(
            draftId: String,
            command: StorylineGenerationCommand,
            serverDraftVersion: Int64?
        ) async
            -> Bool
        { true }
        func saveResult(
            draftId: String,
            generation: StorylineGeneration,
            command: StorylineGenerationCommand,
            progress: CreationProgress,
            serverDraftVersion: Int64?
        ) async -> Bool { true }
        func removeDraftRecord(draftId: String) async -> Bool { true }
    }

    private struct PreviewArtStyles: ArtStyleCatalogSource {
        enum Mode {
            case load, hold, fail
        }

        let mode: Mode

        func artStyles() async throws(CancellationError) -> DomainResult<[ArtStyle]> {
            switch mode {
            case .load: return .success(PreviewData.artStyles)
            case .fail: return .failure(.network)
            case .hold:
                do { try await Task.sleep(for: .seconds(600)) } catch { throw CancellationError() }
                return .failure(.network)
            }
        }
    }

    @MainActor
    @Observable
    private final class PreviewPolicy: CreditPolicyAccess {
        let policy: CreditPolicy?

        init(_ policy: CreditPolicy?) {
            self.policy = policy
        }
    }

    @MainActor
    @Observable
    private final class PreviewTrials: TrialsAccess {
        let trials: Trials?

        init(isFree: Bool) {
            let none = TrialUsage(used: 0, limit: 0)
            trials = Trials(
                chatTurn: none,
                chatImage: none,
                storyCreation: TrialUsage(used: isFree ? 0 : 1, limit: 1),
                storylineGeneration: none
            )
        }

        func refresh() async throws(CancellationError) {}
    }

    private struct PreviewAnalytics: AnalyticsTracking {
        func track(_ event: AnalyticsEvent) {}
    }
#endif
