#if DEBUG
    import Foundation
    import ManyakAnalytics
    import ManyakCommon
    import SwiftUI

    /// 키워드 단계 확인용 화면입니다. 서버 없이 단계의 상태를 열어 캡처합니다. 출시 빌드에는 들어가지 않습니다.
    ///
    /// `-keywordScenario`로 고릅니다.
    /// - `genre`(기본): 장르 탭. 앞 탭을 마치지 않아 나머지 두 칸이 잠겨 있습니다.
    /// - `genreMenu`: 장르 검색 메뉴를 연 장르 탭.
    /// - `protagonist`: 장르를 고르고 주인공 탭으로 옮긴 상태.
    /// - `supporting`: 주인공 특징까지 고르고 주변 인물 한 명을 더한 상태.
    ///
    /// `-keywordAddSupporting <수>`를 주면 2초마다 주변 인물을 하나씩 더해 더한 항목을 보이게 하는 스크롤을 녹화합니다.
    public struct KeywordPreview: View {
        private enum Scenario: String {
            case genre, genreMenu, protagonist, supporting
        }

        @State private var store: KeywordStore
        private let scenario: Scenario

        public init() {
            scenario =
                UserDefaults.standard.string(forKey: "keywordScenario").flatMap(Scenario.init(rawValue:)) ?? .genre
            _store = State(
                wrappedValue: KeywordStore(
                    draftId: "preview-keyword-draft",
                    resume: nil,
                    catalog: PreviewKeywordCatalog(),
                    drafts: PreviewDraftRecords(),
                    sessions: SimpleCreationSessions(),
                    analytics: PreviewKeywordAnalytics(),
                    clock: SystemPreviewClock(),
                    tutorial: PreviewTutorialProgress.fromArguments()
                )
            )
        }

        public var body: some View {
            NavigationStack {
                KeywordScreen(store: store, onOpenStoryline: { _ in }, onClose: {})
            }
            .task {
                try? await Task.sleep(for: .seconds(1))
                switch scenario {
                case .genre:
                    break
                case .genreMenu:
                    store.send(.setGenreMenu(isOpen: true))
                case .protagonist:
                    store.send(.toggleGenre(1))
                    store.send(.toggleGenre(3))
                    store.send(.selectCategory(.protagonist))
                case .supporting:
                    store.send(.toggleGenre(1))
                    store.send(.toggleTag(.protagonist, 101))
                    store.send(.selectCategory(.supportingCharacter))
                    store.send(.addSupporting)
                }
                for _ in 0..<UserDefaults.standard.integer(forKey: "keywordAddSupporting") {
                    try? await Task.sleep(for: .seconds(2))
                    store.send(.addSupporting)
                }
                await sendPreviewCloseIfRequested { store.send(.close) }
            }
        }
    }

    struct PreviewKeywordCatalog: KeywordCatalogSource {
        func keywordTags() async throws(CancellationError) -> DomainResult<[StoryTag]> {
            .success([
                StoryTag(id: 101, name: "다정한", category: .protagonist),
                StoryTag(id: 102, name: "용감한", category: .protagonist),
                StoryTag(id: 103, name: "기억을 잃은", category: .protagonist),
                StoryTag(id: 104, name: "냉철한", category: .protagonist),
                StoryTag(id: 201, name: "수상한", category: .supportingCharacter),
                StoryTag(id: 202, name: "든든한", category: .supportingCharacter),
                StoryTag(id: 203, name: "비밀이 많은", category: .supportingCharacter),
            ])
        }

        func genres(query: String) async throws(CancellationError) -> DomainResult<GenreCatalog> {
            let genres = ["괴담", "로맨스판타지", "먼치킨", "계약결혼", "미스터리", "학원", "현대판타지"]
                .enumerated()
                .map { Genre(id: Int64($0.offset + 1), name: $0.element) }
            let matched = query.isEmpty ? genres : genres.filter { $0.name.contains(query) }
            return .success(GenreCatalog(genres: matched, featured: Array(genres.prefix(4))))
        }
    }

    struct PreviewKeywordAnalytics: AnalyticsTracking {
        func track(_ event: AnalyticsEvent) {}
    }

    struct SystemPreviewClock: AppClock {
        func now() -> Date { Date() }
        func continuousNow() -> ContinuousClock.Instant { .now }
        func sleep(for duration: Duration) async throws(CancellationError) {
            do { try await Task.sleep(for: duration) } catch { throw CancellationError() }
        }
    }
#endif
