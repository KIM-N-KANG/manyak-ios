import Foundation
import ManyakAnalytics
import ManyakCommon

/// 키워드를 고를 인물입니다. 장르는 검색 메뉴와 칩으로만 고릅니다.
public enum KeywordTarget: Equatable, Hashable, Sendable {
    case protagonist
    case supporting(id: Int)
}

public enum KeywordIntent: Sendable {
    case appeared
    case selectCategory(StoryTagCategory)
    case next
    case previous
    case retryTags
    // 장르
    case toggleGenre(Int64)
    case searchGenres(String)
    case setGenreMenu(isOpen: Bool)
    case retryGenres
    // 인물
    case toggleTag(KeywordTarget, Int64)
    case toggleCustom(KeywordTarget, index: Int)
    case addCustom(KeywordTarget, name: String)
    case changeName(KeywordTarget, String)
    case changeGender(KeywordTarget, CharacterGender?)
    case addSupporting
    case removeSupporting(id: Int)
    /// 확인창이 닫히며 보내는 해제보다 늦게 처리돼도 지울 인물을 알도록 대상을 싣습니다.
    case confirmRemoval(id: Int)
    case dismissRemoval
    case toggleCollapse(id: Int)
    case generate
    case retryLoad
    case saveDraft
    /// 앱이 백그라운드로 갔습니다. 바뀐 입력이 있으면 알리지 않고 저장합니다.
    case enteredBackground
    /// 저장 충돌 확인의 선택입니다. `true`면 지금 입력으로 덮어씁니다.
    case resolveDraftConflict(overwrite: Bool)
    /// 헤더 닫기입니다. 잃거나 남는 내용이 있으면 확인을 띄웁니다.
    case close
    case confirmClose
    case dismissClose
}

public enum KeywordEvent: Sendable {
    case tagsLoaded([StoryTag]?)
    case tagsLoading
    case catalogLoaded(GenreCatalog?)
    case categoryChanged(StoryTagCategory)
    case validationFailed(StoryTagCategory)
    case genreToggled(Int64)
    case genreQueryChanged(String)
    case genreMenuChanged(Bool)
    case genreSearchLoading(query: String)
    case genreSearchFinished(query: String, results: [Genre]?)
    case tagToggled(KeywordTarget, Int64)
    case customToggled(KeywordTarget, index: Int)
    case customAdded(KeywordTarget, name: String)
    case nameChanged(KeywordTarget, String)
    case genderChanged(KeywordTarget, CharacterGender?)
    case supportingAdded
    case removalRequested(Int?)
    case supportingRemoved(Int)
    case collapseToggled(Int)
    case generateAttempted
    case generationStarted
    /// 스토리라인 단계가 내용 거절로 돌려보낸 선택 입력입니다.
    case rejectedInputRestored(KeywordDraftSnapshot)
    /// 카드로 연 초안의 입력입니다. 저장한 입력의 기준이 됩니다.
    case draftRestored(KeywordDraftSnapshot)
    case draftLoadChanged(KeywordState.DraftLoad)
    case draftSaved(KeywordDraftSnapshot)
    case draftSaveChanged(DraftSaveState)
    case exitPromptChanged(CreateExitWarning?)
}

public enum KeywordEffect: Equatable, Sendable {
    case openStoryline(draftId: String)
    case draftNotice(DraftSaveNotice)
    /// 카드로 연 초안을 찾지 못해 빈 입력으로 시작합니다.
    case draftNotFound
    case close
}

/// 간편 제작 키워드 단계의 Store입니다. 장르, 주인공, 주변 인물 세 탭의 입력을 받아 스토리라인 생성을 요청합니다.
///
/// 생성 요청은 간편 제작 세션에 넘기고 스토리라인 단계가 받아 보냅니다.
@MainActor
public final class KeywordStore: MviStore<KeywordIntent, KeywordEvent, KeywordState, KeywordEffect> {
    static let genreSearchDelay = Duration.milliseconds(250)
    static let genreLoadingDelay = Duration.milliseconds(200)
    static let genreCacheLimit = 20

    private enum Work: Hashable {
        case tags
        case catalog
        case genreSearch
        case draft
        case draftSave(Int)
        case draftSaveLock
    }

    private let draftId: String
    private let resume: SimpleDraftResume?
    private let drafts: any SimpleDraftStorage
    private let catalog: any KeywordCatalogSource
    private let sessions: SimpleCreationSessions
    private let analytics: any AnalyticsTracking
    private let clock: any AppClock
    /// 첫 진입 안내입니다. 인사와 키워드 단계를 이 화면에서 엽니다.
    public let tutorial: CreateTutorialController
    private var hasAppeared = false
    private var saveCount = 0
    /// 검색어별 성공 결과입니다. 먼저 받은 것부터 지웁니다. 실패는 담지 않습니다.
    private var genreCache: [(query: String, results: [Genre])] = []

    /// `resume`은 제작 탭 카드로 이어서 연 경우의 출처이고, 새 제작이나 앞 단계에서 돌아왔으면 `nil`입니다.
    public convenience init(
        draftId: String,
        resume: SimpleDraftResume?,
        catalog: any KeywordCatalogSource,
        progress: CreationProgressRepository,
        tutorial: any CreateTutorialProgress,
        sessions: SimpleCreationSessions,
        analytics: any AnalyticsTracking,
        clock: any AppClock
    ) {
        self.init(
            draftId: draftId,
            resume: resume,
            catalog: catalog,
            drafts: progress,
            sessions: sessions,
            analytics: analytics,
            clock: clock,
            tutorial: tutorial
        )
    }

    init(
        draftId: String,
        resume: SimpleDraftResume?,
        catalog: any KeywordCatalogSource,
        drafts: any SimpleDraftStorage,
        sessions: SimpleCreationSessions,
        analytics: any AnalyticsTracking,
        clock: any AppClock,
        tutorial: (any CreateTutorialProgress)? = nil
    ) {
        self.tutorial = CreateTutorialController(progress: tutorial, clock: clock, analytics: analytics)
        self.draftId = draftId
        self.resume = resume
        self.drafts = drafts
        self.catalog = catalog
        self.sessions = sessions
        self.analytics = analytics
        self.clock = clock
        super.init(initialState: KeywordState())
        sessions.open(draftId: draftId)
    }

    public override func handle(_ intent: KeywordIntent) async {
        switch intent {
        case .appeared:
            appeared()
        case .selectCategory(let category):
            await move(to: category)
        case .next:
            await next()
        case .previous:
            await awaitDispatchedEvents()
            if let previous = state.activeCategory.previous { await move(to: previous) }
        case .retryTags:
            loadTags()
        case .generate:
            await generate()
        case .retryLoad, .saveDraft, .enteredBackground, .resolveDraftConflict:
            await handleDraft(intent)
        case .close:
            await awaitDispatchedEvents()
            if let warning = state.exitWarning {
                dispatch(.exitPromptChanged(warning))
            } else {
                leave()
            }
        case .confirmClose:
            dispatch(.exitPromptChanged(nil))
            leave()
        case .dismissClose:
            dispatch(.exitPromptChanged(nil))
        case .toggleGenre, .searchGenres, .setGenreMenu, .retryGenres:
            await handleGenre(intent)
        default:
            await handleCharacter(intent)
        }
    }

    private func leave() {
        analytics.track(.createExitClicked(stepName: "keyword", stepNumber: 1))
        emit(.close)
    }

    private func handleDraft(_ intent: KeywordIntent) async {
        switch intent {
        case .retryLoad:
            guard state.draftLoad == .failed, let resume else { return }
            loadDraft(resume)
        case .saveDraft:
            await awaitDispatchedEvents()
            guard state.canSaveDraft else { return }
            saveDraft(notify: true)
        case .enteredBackground:
            await awaitDispatchedEvents()
            guard state.draftLoad == .ready, !state.isGenerating, state.hasUnsavedChanges else { return }
            saveDraft(notify: false)
        case .resolveDraftConflict(let overwrite):
            await awaitDispatchedEvents()
            guard let version = state.draftSave.conflictVersion else { return }
            dispatch(.draftSaveChanged(DraftSaveState()))
            if overwrite { saveDraft(notify: true, overwriting: version) }
        default:
            break
        }
    }

    private func appeared() {
        guard !hasAppeared else { return }
        hasAppeared = true
        if let returning = sessions.takeReturningKeywords(draftId: draftId) {
            dispatch(
                returning.rejected ? .rejectedInputRestored(returning.snapshot) : .draftRestored(returning.snapshot)
            )
        } else if let resume {
            loadDraft(resume)
        }
        analytics.track(.createViewed)
        analytics.track(.createStepViewed(name: "keyword", number: 1))
        loadTags()
        loadCatalog()
    }

    private func next() async {
        await awaitDispatchedEvents()
        guard let next = state.activeCategory.next else { return }
        if state.isComplete(state.activeCategory) {
            await move(to: next)
        } else {
            dispatch(.validationFailed(state.activeCategory))
        }
    }

    private func handleGenre(_ intent: KeywordIntent) async {
        switch intent {
        case .toggleGenre(let id):
            cancel(Work.genreSearch)
            dispatch(.genreToggled(id))
        case .searchGenres(let query):
            searchGenres(String(query.prefix(KeywordState.genreQueryMax)))
        case .setGenreMenu(let isOpen):
            dispatch(.genreMenuChanged(isOpen))
            if isOpen {
                await awaitDispatchedEvents()
                searchGenres(state.genreQuery, delay: false)
            } else {
                cancel(Work.genreSearch)
            }
        case .retryGenres:
            await awaitDispatchedEvents()
            if state.catalog == nil {
                dispatch(.genreQueryChanged(state.genreQuery))
                loadCatalog()
            } else {
                searchGenres(state.genreQuery, delay: false)
            }
        default:
            break
        }
    }

    private func handleCharacter(_ intent: KeywordIntent) async {
        switch intent {
        case .toggleTag(let target, let id):
            dispatch(.tagToggled(target, id))
        case .toggleCustom(let target, let index):
            dispatch(.customToggled(target, index: index))
        case .addCustom(let target, let name):
            await addCustom(target, name: name)
        case .changeName(let target, let name):
            dispatch(.nameChanged(target, String(name.prefix(KeywordState.nameMax))))
        case .changeGender(let target, let gender):
            dispatch(.genderChanged(target, gender))
        case .addSupporting:
            dispatch(.supportingAdded)
        case .removeSupporting(let id):
            await awaitDispatchedEvents()
            guard let character = state.supporting.first(where: { $0.id == id })?.character else { return }
            dispatch(character.hasInput ? .removalRequested(id) : .supportingRemoved(id))
        case .confirmRemoval(let id):
            dispatch(.supportingRemoved(id))
        case .dismissRemoval:
            dispatch(.removalRequested(nil))
        case .toggleCollapse(let id):
            dispatch(.collapseToggled(id))
        default:
            break
        }
    }

    public override nonisolated static func reduce(_ state: KeywordState, _ event: KeywordEvent) -> KeywordState {
        KeywordReducer.reduce(state, event)
    }

    // MARK: 이동과 생성

    private func move(to category: StoryTagCategory) async {
        await awaitDispatchedEvents()
        guard state.isUnlocked(category) else { return }
        let from = state.activeCategory
        if from != category {
            analytics.track(.tagCategorySelected(from: from, to: category))
        }
        dispatch(.categoryChanged(category))
    }

    private func addCustom(_ target: KeywordTarget, name: String) async {
        let trimmed = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(KeywordState.customKeywordMax))
        guard !trimmed.isEmpty else { return }
        await awaitDispatchedEvents()
        guard let character = state.character(target), character.featureCount < KeywordState.featureMax else { return }
        analytics.track(.addTagSubmitted(category: target == .protagonist ? .protagonist : .supportingCharacter))
        dispatch(.customAdded(target, name: trimmed))
    }

    private func generate() async {
        dispatch(.generateAttempted)
        await awaitDispatchedEvents()
        guard state.canGenerate, !state.isGenerating else { return }
        dispatch(.generationStarted)
        analytics.track(.storyGenerationRequested)
        let command = StorylineGenerationCommand(requestId: UUID().uuidString.lowercased(), keywords: state.snapshot)
        var names: [Int64: String] = [:]
        for tag in state.allTags { names[tag.id] = tag.name }
        for genre in state.catalog?.genres ?? [] { names[genre.id] = genre.name }
        sessions.requestGeneration(command, draftId: draftId, tagNames: names)
        emit(.openStoryline(draftId: draftId))
    }

    // MARK: 초안

    /// 카드로 연 초안을 읽습니다. 키워드 단계를 지난 초안이면 스토리라인 단계로 넘깁니다.
    private func loadDraft(_ resume: SimpleDraftResume) {
        dispatch(.draftLoadChanged(.loading))
        let (drafts, draftId) = (drafts, draftId)
        launch(Work.draft) { [weak self] output throws(CancellationError) in
            let opening = await drafts.openDraft(draftId: draftId, from: resume)
            await self?.finishLoad(opening, output: output)
        }
    }

    private func finishLoad(_ opening: SimpleDraftOpening, output: MviOutput<KeywordEvent, KeywordEffect>) {
        switch opening {
        case .keyword(let snapshot, let version):
            sessions.serverDraftVersion = version
            output.send(.draftRestored(snapshot))
        case .storyline(let record):
            switch record {
            case .generating(_, let version):
                sessions.serverDraftVersion = version
            case .result(let generation, let command, let progress, let completion, let version):
                sessions.serverDraftVersion = version
                sessions.updateStorylines(
                    StorylineSessionResult(
                        generation: generation,
                        command: command,
                        progress: progress,
                        completion: completion
                    ),
                    draftId: draftId
                )
                sessions.markStorylinesSaved(draftId: draftId)
            }
            output.emit(.openStoryline(draftId: draftId))
        case .notFound(let version):
            sessions.serverDraftVersion = version ?? 0
            output.send(.draftLoadChanged(.ready))
            output.emit(.draftNotFound)
        case .failed:
            output.send(.draftLoadChanged(.failed))
        }
    }

    /// 사용자가 누른 저장만 버튼을 잠그고 결과를 알립니다. 백그라운드 저장은 실패와 충돌도 알리지 않습니다.
    private func saveDraft(notify: Bool, overwriting: Int64? = nil) {
        if notify { dispatch(.draftSaveChanged(DraftSaveState(status: .saving))) }
        saveCount += 1
        let snapshot = state.snapshot
        let (sessions, drafts, draftId, clock, analytics) = (sessions, drafts, draftId, clock, analytics)
        launch(Work.draftSave(saveCount)) { [weak self] output throws(CancellationError) in
            let result = await sessions.saveKeywords(
                snapshot,
                draftId: draftId,
                storage: drafts,
                overwriting: overwriting
            )
            if case .saved = result {
                analytics.track(.createDraftSaved(step: "keyword"))
                await output.send(.draftSaved(snapshot))
            }
            guard notify else { return }
            let (next, notice) = DraftSaveState.after(result)
            await output.send(.draftSaveChanged(next))
            if let notice { await output.emit(.draftNotice(notice)) }
            guard next.status == .saved else { return }
            _ = await self?.launch(Work.draftSaveLock, policy: .restart) { output throws(CancellationError) in
                try await clock.sleep(for: DraftSaveState.lockDuration)
                await output.send(.draftSaveChanged(DraftSaveState()))
            }
        }
    }

    // MARK: 목록

    private func loadTags() {
        let catalog = catalog
        dispatch(.tagsLoading)
        launch(Work.tags, policy: .restart) { output throws(CancellationError) in
            let result = try await catalog.keywordTags()
            await output.send(.tagsLoaded(try? result.get()))
        }
    }

    private func loadCatalog() {
        let catalog = catalog
        launch(Work.catalog) { output throws(CancellationError) in
            let result = try await catalog.genres(query: "")
            await output.send(.catalogLoaded(try? result.get()))
        }
    }

    /// 입력이 멈추고 250ms 뒤 요청하고, 실제 요청이 200ms를 넘으면 로딩 문구를 보입니다. 빈 검색어는 전체 목록을 다시 씁니다.
    private func searchGenres(_ query: String, delay: Bool = true) {
        dispatch(.genreQueryChanged(query))
        // 빈 검색어는 받아 둔 전체 목록을 다시 씁니다. 아직 받는 중이면 그 결과가 메뉴를 채웁니다.
        if query.isEmpty {
            cancel(Work.genreSearch)
            if let genres = state.catalog?.genres {
                dispatch(.genreSearchFinished(query: query, results: genres))
            } else {
                loadCatalog()
            }
            return
        }
        let catalog = catalog
        let clock = clock
        let cached = genreCache.first { $0.query == query }?.results
        launch(Work.genreSearch, policy: .restart) { [weak self] output throws(CancellationError) in
            if delay { try await clock.sleep(for: Self.genreSearchDelay) }
            if let cached {
                await output.send(.genreSearchFinished(query: query, results: cached))
                return
            }
            // 로딩 문구 타이머는 응답이 오면 끕니다. 늦게 와도 같은 검색어가 아직 찾는 중일 때만 반영됩니다.
            let loading = Task {
                try? await clock.sleep(for: Self.genreLoadingDelay)
                guard !Task.isCancelled else { return }
                await output.send(.genreSearchLoading(query: query))
            }
            defer { loading.cancel() }
            let result = try await catalog.genres(query: query)
            let results = try? result.get().genres
            if let results { await self?.cacheGenres(query: query, results: results) }
            await output.send(.genreSearchFinished(query: query, results: results))
        }
    }

    private func cacheGenres(query: String, results: [Genre]) {
        genreCache.removeAll { $0.query == query }
        genreCache.append((query, results))
        if genreCache.count > Self.genreCacheLimit { genreCache.removeFirst() }
    }
}
