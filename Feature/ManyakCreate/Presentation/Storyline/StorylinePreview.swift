#if DEBUG
    import Foundation
    import ManyakAnalytics
    import ManyakCommon
    import SwiftUI

    /// 스토리라인 단계 확인용 화면입니다. 서버와 이프 없이 단계의 상태를 열어 캡처합니다. 출시 빌드에는 들어가지 않습니다.
    ///
    /// `-storylineScenario`로 고릅니다.
    /// - `result`(기본): 결과 세 개. `-storylineTab <0~2>`로 탭, `-storylineRating good|bad`로 평가를 켭니다.
    /// - `generating`: 생성 중. 지연 힌트는 15초와 30초 뒤에 나옵니다(`-storylineFastHints YES`면 1.5초와 3초).
    /// - `failed`: 첫 생성 실패. `regenerateFailed`: 결과 뒤 다시 만들기 실패. `empty`: 결과가 비어 있음.
    /// - `keywords`: 결과 위에 선택한 키워드 보기 시트. `keywordsFailed`: 키워드 이름을 받지 못한 시트.
    public struct StorylinePreview: View {
        private enum Scenario: String {
            case result, generating, failed, regenerateFailed, empty, keywords, keywordsFailed
        }

        @State private var store: StorylineStore
        private let scenario: Scenario

        public init() {
            let defaults = UserDefaults.standard
            let scenario = defaults.string(forKey: "storylineScenario").flatMap(Scenario.init(rawValue:)) ?? .result
            self.scenario = scenario
            let sessions = SimpleCreationSessions()
            let records = PreviewRecords()
            let requests = PreviewRequests(failsGenerate: scenario == .failed || scenario == .regenerateFailed)
            switch scenario {
            case .generating:
                records.record = .generating(PreviewData.command, serverDraftVersion: 0)
            case .failed:
                sessions.requestGeneration(PreviewData.command, draftId: PreviewData.draftId, tagNames: [:])
            case .empty:
                records.record = .result(
                    StorylineGeneration(simpleCreationId: 1, storylines: []),
                    command: PreviewData.command,
                    progress: CreationProgress(),
                    serverDraftVersion: 0
                )
            default:
                let tab = defaults.integer(forKey: "storylineTab")
                records.record = .result(
                    PreviewData.generation,
                    command: PreviewData.command,
                    progress: CreationProgress(activeStorylineIndex: tab),
                    serverDraftVersion: 0
                )
            }
            let fast = defaults.bool(forKey: "storylineFastHints")
            _store = State(
                wrappedValue: StorylineStore(
                    draftId: PreviewData.draftId,
                    resume: scenario != .failed,
                    requests: requests,
                    records: records,
                    catalog: PreviewCatalog(fails: scenario == .keywordsFailed),
                    sessions: sessions,
                    analytics: PreviewAnalytics(),
                    clock: PreviewClock(scale: fast ? 0.1 : 1)
                )
            )
        }

        public var body: some View {
            NavigationStack {
                StorylineScreen(
                    store: store,
                    onOpenAdditionalInfo: { _, _ in },
                    onRestartAtKeyword: { _ in },
                    onClose: {}
                )
            }
            .task {
                try? await Task.sleep(for: .seconds(1))
                switch scenario {
                case .regenerateFailed: store.send(.regenerate)
                case .keywords, .keywordsFailed: store.send(.showKeywords)
                default:
                    switch UserDefaults.standard.string(forKey: "storylineRating") {
                    case "good": store.send(.toggleRating(.good))
                    case "bad": store.send(.toggleRating(.bad))
                    default: break
                    }
                }
            }
        }
    }

    private enum PreviewData {
        static let draftId = "preview-draft"
        static let command = StorylineGenerationCommand(
            requestId: "preview-request",
            genreTagIds: [1, 2],
            protagonist: .init(name: "서린", gender: .female, featureTagIds: [101, 102], customTags: ["기억을 잃은"]),
            supportingCharacters: [
                .init(name: nil, gender: nil, featureTagIds: [201], customTags: []),
                .init(name: "도윤", gender: .male, featureTagIds: [], customTags: ["비밀이 많은"]),
            ]
        )
        static let generation = StorylineGeneration(
            simpleCreationId: 42,
            storylines: [
                .init(
                    id: 1,
                    storyline: "막차가 끊긴 밤, 서린은 아무도 없는 역에서 *낯선 안내 방송*을 듣는다. "
                        + "방송은 매일 밤 같은 시각, 존재하지 않는 **0호선**의 도착을 알린다.\n\n"
                        + "기억을 잃은 채 깨어난 서린은 열차에 오르는 사람들 사이에서 자신을 아는 듯한 남자, 도윤을 만난다. "
                        + "그는 다음 역에 내리면 다시는 돌아올 수 없다고 경고하지만 이유는 말하지 않는다."
                ),
                .init(
                    id: 2,
                    storyline: "서린은 낡은 서점에서 자신의 이름이 적힌 일기장을 발견한다. 일기장의 마지막 장은 "
                        + "*내일 날짜*로 끝나 있고, 그날 서린은 누군가를 잃게 된다고 적혀 있다."
                ),
                .init(
                    id: 3,
                    storyline: "축제가 한창인 마을에서 서린은 매년 같은 날 사라지는 사람들의 명단을 손에 넣는다. "
                        + "명단의 마지막 줄에는 **도윤**의 이름이 있다."
                ),
            ]
        )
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

    private struct PreviewRequests: StorylineRequests {
        let failsGenerate: Bool

        func generate(
            _ command: StorylineGenerationCommand
        ) async throws(CancellationError) -> DomainResult<StorylineGeneration> {
            do { try await Task.sleep(for: .seconds(1)) } catch { throw CancellationError() }
            return failsGenerate
                ? .failure(.server(status: 502, code: nil, requestId: nil)) : .success(PreviewData.generation)
        }

        func creationStatus(requestId: String) async throws(CancellationError) -> DomainResult<CreationRequestStatus> {
            .success(.pending)
        }

        func rate(storylineId: Int64, rating: StorylineRating?) async throws(CancellationError) -> DomainResult<Void> {
            .success(())
        }
    }

    private struct PreviewCatalog: KeywordCatalogSource {
        let fails: Bool

        func keywordTags() async throws(CancellationError) -> DomainResult<[StoryTag]> {
            if fails { return .failure(.network) }
            return .success([
                StoryTag(id: 101, name: "다정한", category: .protagonist),
                StoryTag(id: 102, name: "용감한", category: .protagonist),
                StoryTag(id: 201, name: "수상한", category: .supportingCharacter),
            ])
        }

        func genres(query: String) async throws(CancellationError) -> DomainResult<GenreCatalog> {
            if fails { return .failure(.network) }
            let genres = [Genre(id: 1, name: "미스터리"), Genre(id: 2, name: "판타지")]
            return .success(GenreCatalog(genres: genres, featured: genres))
        }
    }

    private struct PreviewAnalytics: AnalyticsTracking {
        func track(_ event: AnalyticsEvent) {}
    }

    /// 기다리는 시간만 줄인 시계입니다.
    private struct PreviewClock: AppClock {
        let scale: Double

        func now() -> Date { Date() }
        func continuousNow() -> ContinuousClock.Instant { .now }
        func sleep(for duration: Duration) async throws(CancellationError) {
            do { try await Task.sleep(for: duration * scale) } catch { throw CancellationError() }
        }
    }
#endif
