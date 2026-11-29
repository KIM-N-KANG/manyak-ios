import Foundation
import ManyakAnalytics
import ManyakTesting
import Synchronization
import Testing

@testable import ManyakCommon
@testable import ManyakCreate

@MainActor
@Suite("키워드 단계 Store")
struct KeywordStoreTests {
    private let analytics = CreateAnalyticsLog()
    private let catalog = FakeKeywordCatalog()
    private let sessions = SimpleCreationSessions()
    private let clock = ManualClock()

    private func makeStore() -> (KeywordStore, CreateCollectedEffects<KeywordEffect>) {
        let store = KeywordStore(
            draftId: "d1",
            catalog: catalog,
            sessions: sessions,
            analytics: analytics,
            clock: clock
        )
        return (store, CreateCollectedEffects(store.effects()))
    }

    private func loadedStore() async -> (KeywordStore, CreateCollectedEffects<KeywordEffect>) {
        let (store, effects) = makeStore()
        store.send(.appeared)
        _ = await waitUntil { store.state.catalog != nil && store.state.tags != .loading }
        return (store, effects)
    }

    @Test("처음 보이면 키워드와 장르를 읽고 장르를 고르기 전에는 다음 탭이 잠긴다")
    func loadsAndLocks() async {
        let (store, _) = await loadedStore()
        #expect(store.state.tags(for: .protagonist).map(\.id) == [101, 102, 103, 104])
        #expect(!store.state.isUnlocked(.protagonist))
        store.send(.selectCategory(.protagonist))
        store.send(.next)
        #expect(await waitUntil { store.state.validationErrorCategory == .genre })
        #expect(store.state.activeCategory == .genre)
        #expect(store.state.footerError == .selectKeyword)
        #expect(analytics.names.prefix(2) == ["client_storyCreate_viewed", "client_storyCreate_step_viewed"])
    }

    @Test("장르는 3개까지 고르고 대표 밖 장르는 고른 순서로 칩 뒤에 남는다")
    func genreSelection() async {
        let (store, _) = await loadedStore()
        for id: Int64 in [6, 1, 5, 2] { store.send(.toggleGenre(id)) }
        #expect(await waitUntil { store.state.genres == [6, 1, 5] })
        #expect(store.state.genreChips.map(\.id) == [1, 2, 3, 4, 6, 5])
        store.send(.toggleGenre(6))
        #expect(await waitUntil { store.state.genres == [1, 5] })
        // 해제해도 칩 자리는 남습니다.
        #expect(store.state.genreChips.map(\.id) == [1, 2, 3, 4, 6, 5])
        #expect(store.state.validationErrorCategory == nil)
    }

    @Test("장르를 고르면 다음으로 주인공 탭에 가고 이동을 기록한다")
    func movesForward() async {
        let (store, _) = await loadedStore()
        store.send(.toggleGenre(1))
        store.send(.next)
        #expect(await waitUntil { store.state.activeCategory == .protagonist })
        #expect(analytics.names.contains("client_storyCreate_tagCategory_selected"))
    }

    @Test("특징은 제공 키워드와 직접 넣은 키워드를 합쳐 3개까지이고 직접 넣은 키워드는 다듬어 15자까지다")
    func featureCap() async {
        let (store, _) = await loadedStore()
        store.send(.toggleTag(.protagonist, 101))
        store.send(.addCustom(.protagonist, name: "  아주 아주 아주 긴 직접 입력 키워드  "))
        store.send(.toggleTag(.protagonist, 102))
        store.send(.toggleTag(.protagonist, 103))
        store.send(.addCustom(.protagonist, name: "무시"))
        store.send(.addCustom(.protagonist, name: "   "))
        #expect(await waitUntil { store.state.protagonist.featureCount == 3 })
        #expect(store.state.protagonist.customTags.map(\.name) == ["아주 아주 아주 긴 직접 입"])
        #expect(store.state.protagonist.selectedTagIds == [101, 102])
        // 직접 넣은 키워드는 해제해도 남고 다시 고를 수 있습니다.
        store.send(.toggleCustom(.protagonist, index: 0))
        #expect(await waitUntil { store.state.protagonist.featureCount == 2 })
        #expect(store.state.protagonist.customTags.count == 1)
    }

    @Test("이름은 NFC 정규화와 공백, 대소문자를 무시해 비교하고 겹치면 뒤 인물만 표시하며 생성하지 않는다")
    func duplicateNames() async {
        let (store, effects) = await loadedStore()
        store.send(.toggleGenre(1))
        store.send(.toggleTag(.protagonist, 101))
        store.send(.changeName(.protagonist, "Han Do"))
        store.send(.changeName(.supporting(id: 1), "handO"))
        #expect(await waitUntil { store.state.duplicateNameIds == [1] })
        store.send(.generate)
        #expect(await waitUntil { store.state.footerError == .duplicateName || store.state.activeCategory != .genre })
        #expect(effects.received.isEmpty)
        #expect(store.state.showsDuplicateFooterError)
    }

    @Test("입력이 있는 주변 인물은 확인 뒤 지우고 빈 인물은 바로 지운다")
    func removeSupporting() async {
        let (store, _) = await loadedStore()
        store.send(.addSupporting)
        store.send(.changeName(.supporting(id: 1), "이서연"))
        store.send(.removeSupporting(id: 2))
        #expect(await waitUntil { store.state.supporting.map(\.id) == [1] })
        store.send(.removeSupporting(id: 1))
        #expect(await waitUntil { store.state.pendingRemoval == 1 })
        store.send(.confirmRemoval)
        #expect(await waitUntil { store.state.supporting.isEmpty && store.state.pendingRemoval == nil })
    }

    @Test("주변 인물은 5명까지다")
    func supportingLimit() async {
        let (store, _) = await loadedStore()
        for _ in 0..<6 { store.send(.addSupporting) }
        #expect(await waitUntil { store.state.supporting.count == 5 })
    }

    @Test("생성은 키워드 입력으로 요청을 만들어 세션에 넘기고 스토리라인 단계로 간다")
    func generate() async {
        let (store, effects) = await loadedStore()
        store.send(.toggleGenre(2))
        store.send(.toggleTag(.protagonist, 101))
        store.send(.changeName(.protagonist, "  서지우 "))
        store.send(.changeGender(.protagonist, .female))
        store.send(.toggleTag(.supporting(id: 1), 201))
        store.send(.generate)
        #expect(await waitUntil { effects.received == [.openStoryline(draftId: "d1")] })
        let command = sessions.takePendingGeneration(draftId: "d1")
        #expect(command?.genreTagIds == [2])
        #expect(command?.protagonist == .init(name: "서지우", gender: .female, featureTagIds: [101], customTags: []))
        #expect(command?.supportingCharacters == [.init(name: nil, gender: nil, featureTagIds: [201], customTags: [])])
        #expect(command?.customGenreTags == [])
        #expect(command?.parentCreationId == nil)
        #expect(sessions.tagNames[101] == "다정한")
        #expect(sessions.tagNames[2] == "판타지")
        #expect(analytics.names.contains("client_storyCreate_storyGeneration_requested"))
        #expect(store.state.isGenerating)
    }

    @Test("장르 검색은 입력이 멈추고 250ms 뒤 보내고 결과를 검색어별로 다시 쓴다")
    func genreSearch() async {
        let (store, _) = await loadedStore()
        let before = catalog.queries.count
        store.send(.searchGenres("로"))
        store.send(.searchGenres("로맨"))
        #expect(await waitUntil { clock.pendingSleepCount == 1 && store.state.genreQuery == "로맨" })
        clock.advance(by: .milliseconds(250))
        #expect(await waitUntil { !store.state.genreSearching && store.state.genreMenuOpen })
        #expect(catalog.queries.dropFirst(before) == ["로맨"])
        #expect(store.state.genreResults.map(\.name) == ["로맨스"])
        store.send(.setGenreMenu(isOpen: false))
        store.send(.searchGenres("로맨"))
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        clock.advance(by: .milliseconds(250))
        #expect(await waitUntil { !store.state.genreSearching })
        #expect(catalog.queries.dropFirst(before) == ["로맨"])
    }

    @Test("장르 검색이 실패하면 결과를 비우고 다시 시도를 보인다")
    func genreSearchFailure() async {
        let (store, _) = await loadedStore()
        catalog.failsSearch = true
        store.send(.setGenreMenu(isOpen: true))
        store.send(.searchGenres("판"))
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        clock.advance(by: .milliseconds(250))
        #expect(await waitUntil { store.state.genreSearchFailed })
        #expect(store.state.genreResults.isEmpty)
    }

    @Test("키워드를 받지 못하면 하단 버튼을 막고 다시 불러오면 푼다")
    func tagsFailure() async {
        catalog.failsTags = true
        let (store, _) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { store.state.tags == .failed })
        #expect(!store.state.isFooterEnabled)
        catalog.failsTags = false
        store.send(.retryTags)
        #expect(await waitUntil { store.state.isFooterEnabled && store.state.tags != .loading })
    }
}

final class FakeKeywordCatalog: KeywordCatalogSource {
    private struct State {
        var failsTags = false
        var failsSearch = false
        var queries: [String] = []
    }

    private let state = Mutex(State())
    var failsTags: Bool {
        get { state.withLock { $0.failsTags } }
        set { state.withLock { $0.failsTags = newValue } }
    }
    var failsSearch: Bool {
        get { state.withLock { $0.failsSearch } }
        set { state.withLock { $0.failsSearch = newValue } }
    }
    var queries: [String] { state.withLock { $0.queries } }

    static let genres = [
        Genre(id: 1, name: "로맨스"), Genre(id: 2, name: "판타지"), Genre(id: 3, name: "미스터리"), Genre(id: 4, name: "괴담"),
        Genre(id: 5, name: "무협"), Genre(id: 6, name: "타임루프"),
    ]

    func keywordTags() async throws(CancellationError) -> DomainResult<[StoryTag]> {
        if failsTags { return .failure(.network) }
        return .success(
            [101, 102, 103, 104].map { StoryTag(id: $0, name: $0 == 101 ? "다정한" : "특징\($0)", category: .protagonist) }
                + [StoryTag(id: 201, name: "수상한", category: .supportingCharacter)]
        )
    }

    func genres(query: String) async throws(CancellationError) -> DomainResult<GenreCatalog> {
        let fails = state.withLock { state in
            if !query.isEmpty { state.queries.append(query) }
            return state.failsSearch && !query.isEmpty
        }
        if fails { return .failure(.network) }
        let found = query.isEmpty ? Self.genres : Self.genres.filter { $0.name.hasPrefix(query) }
        return .success(GenreCatalog(genres: found, featured: Array(Self.genres.prefix(4))))
    }
}

final class CreateAnalyticsLog: AnalyticsTracking {
    private let tracked = Mutex<[AnalyticsEvent]>([])
    var names: [String] { tracked.withLock { $0.map(\.name) } }

    func track(_ event: AnalyticsEvent) {
        tracked.withLock { $0.append(event) }
    }
}

@MainActor
final class CreateCollectedEffects<Effect: Sendable> {
    private(set) var received: [Effect] = []

    init(_ effects: AsyncStream<Effect>) {
        Task { [weak self] in
            for await effect in effects {
                self?.received.append(effect)
            }
        }
    }
}
