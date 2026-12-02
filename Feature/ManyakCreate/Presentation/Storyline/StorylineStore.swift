import Foundation
import ManyakAnalytics
import ManyakCommon

public enum StorylineIntent: Sendable {
    case appeared
    /// 화면이 보이고 앱이 포그라운드인지입니다. 복구 조회는 둘 다일 때만 돕니다.
    case visibilityChanged(isVisible: Bool, isForeground: Bool)
    case selectTab(Int)
    case toggleRating(StorylineRating)
    case regenerate
    case select
    case showKeywords
    case retryKeywords
    case dismissKeywords
    case retryLoad
    case saveDraft
    /// 앱이 백그라운드로 갔습니다. 바뀐 입력이 있으면 알리지 않고 저장합니다.
    case enteredBackground
    /// 저장 충돌 확인의 선택입니다. `true`면 지금 입력으로 덮어씁니다.
    case resolveDraftConflict(overwrite: Bool)
    case close
}

public enum StorylineEvent: Sendable {
    case generationStarted(hasKeywords: Bool)
    case delayHintReached(Int)
    case generated(StorylineGeneration, activeIndex: Int)
    case generationFailed(previous: StorylineGeneration?, activeIndex: Int)
    case tabSelected(Int)
    case ratingChanged(Int64, StorylineRating?)
    case keywordsSheetChanged(StorylineState.KeywordsSheet?)
    case loadFailed
    case restoreRetried
    case draftSaveChanged(DraftSaveState)
    case leaving
    case tutorialSkipped
}

public enum StorylineEffect: Equatable, Sendable {
    case openAdditionalInfo(draftId: String, storylineIndex: Int)
    /// 같은 초안의 키워드 단계로 바꿉니다. `notFound`면 이어 갈 기록을 찾지 못했다고 알립니다.
    case restartAtKeyword(draftId: String, notFound: Bool)
    case ratingSyncFailed
    case draftNotice(DraftSaveNotice)
    case close
}

/// 간편 제작 스토리라인 단계의 Store입니다. 생성 요청을 보내고 결과 세 개 중 하나를 고르게 합니다.
///
/// 보내기 전에 기기 기록을 생성 중으로 남겨 응답을 잃어도 복구 조회로 이어 갑니다. 결과와 진행은 간편 제작 세션에도
/// 남겨 추가 정보 단계가 읽습니다. 평가는 기록하지 않고 화면 수명 동안만 둡니다.
@MainActor
public final class StorylineStore: MviStore<StorylineIntent, StorylineEvent, StorylineState, StorylineEffect> {
    nonisolated static let recoveryInterval = Duration.seconds(3)
    nonisolated static let ratingSyncDelay = Duration.milliseconds(300)
    nonisolated static let delayHintTimes = [Duration.seconds(15), Duration.seconds(30)]

    private enum Work: Hashable {
        case restore
        case generate
        case recovery
        case delayHints
        case keywords
        case ratingDelay(Int64)
        case ratingSync(Int64)
        case draftSave(Int)
        case draftSaveLock
    }

    private let draftId: String
    private let resume: SimpleDraftResume?
    private let requests: any StorylineRequests
    private let records: any SimpleDraftRecords
    private let catalog: any KeywordCatalogSource
    private let sessions: SimpleCreationSessions
    private let analytics: any AnalyticsTracking
    private let clock: any AppClock
    public let tutorial: CreateTutorialController
    private var hasAppeared = false
    private var isVisible = false
    private var isForeground = true
    private var saveCount = 0

    /// 마지막으로 보낸 요청입니다. 실패 뒤 다시 만들기는 이것을 그대로 다시 보냅니다.
    private var lastCommand: StorylineGenerationCommand?
    /// 보여 주는 결과와 그 결과를 만든 요청, 진행입니다. 추가 정보 단계도 같은 진행을 바꾸므로 세션에 하나만 둡니다.
    private var result: StorylineSessionResult? {
        get { sessions.storylines(draftId: draftId) }
        set { sessions.updateStorylines(newValue, draftId: draftId) }
    }
    /// 결과를 기다리는 요청입니다. 있으면 화면이 보이는 동안 복구 조회합니다.
    private var recoveryTarget: StorylineGenerationCommand?
    private var isGenerating = false
    private var desiredRatings: [Int64: StorylineRating] = [:]
    private var syncedRatings: [Int64: StorylineRating] = [:]

    /// `resume`은 제작 탭 카드로 이어서 연 경우의 출처이고, 새 제작이나 앞 단계에서 넘어왔으면 `nil`입니다.
    public convenience init(
        draftId: String,
        resume: SimpleDraftResume?,
        requests: any StorylineRequests,
        progress: CreationProgressRepository,
        catalog: any KeywordCatalogSource,
        tutorial: any CreateTutorialProgress,
        sessions: SimpleCreationSessions,
        analytics: any AnalyticsTracking,
        clock: any AppClock
    ) {
        self.init(
            draftId: draftId,
            resume: resume,
            requests: requests,
            records: progress,
            catalog: catalog,
            sessions: sessions,
            analytics: analytics,
            clock: clock,
            tutorial: tutorial
        )
    }

    init(
        draftId: String,
        resume: SimpleDraftResume?,
        requests: any StorylineRequests,
        records: any SimpleDraftRecords,
        catalog: any KeywordCatalogSource,
        sessions: SimpleCreationSessions,
        analytics: any AnalyticsTracking,
        clock: any AppClock,
        tutorial: (any CreateTutorialProgress)? = nil
    ) {
        self.tutorial = CreateTutorialController(progress: tutorial, clock: clock, analytics: analytics)
        self.draftId = draftId
        self.resume = resume
        self.requests = requests
        self.records = records
        self.catalog = catalog
        self.sessions = sessions
        self.analytics = analytics
        self.clock = clock
        super.init(initialState: StorylineState())
        sessions.open(draftId: draftId)
    }

    public override func handle(_ intent: StorylineIntent) async {
        switch intent {
        case .appeared:
            appeared()
        case .visibilityChanged(let isVisible, let isForeground):
            self.isVisible = isVisible
            self.isForeground = isForeground
            updateRecovery()
        case .selectTab(let index):
            selectTab(index)
        case .toggleRating(let rating):
            await toggleRating(rating)
        case .regenerate:
            regenerate()
        case .select:
            await select()
        case .showKeywords, .retryKeywords:
            if case .showKeywords = intent, let generation = result?.generation {
                analytics.track(.selectedTagsClicked(creationId: generation.simpleCreationId))
            }
            showKeywords()
        case .dismissKeywords:
            cancel(Work.keywords)
            dispatch(.keywordsSheetChanged(nil))
        case .retryLoad, .saveDraft, .enteredBackground, .resolveDraftConflict:
            await handleDraft(intent)
        case .close:
            analytics.track(.createExitClicked(stepName: "storylineSelect", stepNumber: 2))
            sessions.leave(draftId: draftId)
            emit(.close)
        }
    }

    public override nonisolated static func reduce(_ state: StorylineState, _ event: StorylineEvent) -> StorylineState {
        StorylineReducer.reduce(state, event)
    }

    // MARK: 진입

    private func appeared() {
        guard !hasAppeared else { return }
        hasAppeared = true
        analytics.track(.createStepViewed(name: "storylineSelect", number: 2))
        if resume == nil, let command = sessions.takePendingGeneration(draftId: draftId) {
            start(command)
            return
        }
        if let kept = result {
            // 화면을 다시 만들었거나 위의 추가 정보 단계가 먼저 기록을 읽었으면 세션의 결과를 씁니다.
            lastCommand = kept.command
            dispatch(.generated(kept.generation, activeIndex: kept.progress.activeStorylineIndex))
            return
        }
        launch(Work.restore) { [weak self] output throws(CancellationError) in
            await self?.restore(output: output)
        }
    }

    /// 기기 기록이 정본입니다. 생성 중이면 복구 조회로, 결과면 그 결과로 엽니다. 없으면 키워드 단계로 다시 시작합니다.
    /// 카드로 열었으면 기기 기록이 없을 때 서버 초안을 읽고, 서버 카드면 서버 초안만 읽습니다.
    private func restore(output: MviOutput<StorylineEvent, StorylineEffect>) async {
        let record: StorylineRecord?
        if let resume {
            switch await records.openDraft(draftId: draftId, from: resume) {
            case .storyline(let opened):
                record = opened
            case .keyword(let snapshot, let version):
                sessions.serverDraftVersion = version
                sessions.restoreKeywords(snapshot, draftId: draftId)
                output.emit(.restartAtKeyword(draftId: draftId, notFound: false))
                return
            case .notFound(let version):
                sessions.serverDraftVersion = version ?? 0
                output.emit(.restartAtKeyword(draftId: draftId, notFound: true))
                return
            case .failed:
                output.send(.loadFailed)
                return
            }
        } else {
            record = await records.storylineRecord(draftId: draftId)
        }
        switch record {
        case .generating(let command, let version):
            sessions.serverDraftVersion = version
            lastCommand = command
            recoveryTarget = command
            beginGenerating()
            updateRecovery()
        case .result(let generation, let command, let progress, let completion, let version):
            sessions.serverDraftVersion = version
            lastCommand = command
            let progress = progress.clampingActiveIndex(to: generation)
            // 기록을 읽는 사이 위의 추가 정보 단계가 같은 기록으로 세션을 채우고 바꿨으면 그 진행을 지킵니다.
            if result == nil {
                result = StorylineSessionResult(
                    generation: generation,
                    command: command,
                    progress: progress,
                    completion: completion
                )
                sessions.markStorylinesSaved(draftId: draftId)
            }
            guard let shown = result else { return }
            if resume != nil, shown.progress.selectedStorylineIndex != nil { output.send(.tutorialSkipped) }
            output.send(.generated(shown.generation, activeIndex: shown.progress.activeStorylineIndex))
            // 서버 카드는 추가 정보 단계를 쌓지 않고 열리므로 고른 스토리라인이 있으면 여기서 넘어갑니다.
            if resume == .server, let index = shown.progress.selectedStorylineIndex {
                output.emit(.openAdditionalInfo(draftId: draftId, storylineIndex: index))
            }
        case nil:
            output.emit(.restartAtKeyword(draftId: draftId, notFound: resume != nil))
        }
    }

    // MARK: 생성

    private func regenerate() {
        guard !isRunning(Work.generate), !isGenerating, let lastCommand else { return }
        if let generation = result?.generation {
            analytics.track(.regenerateClicked(creationId: generation.simpleCreationId))
        }
        // 보여 주는 결과의 요청이 마지막 요청이면 새 결과를 만들고, 실패한 요청이면 같은 요청을 다시 보냅니다.
        let command =
            result?.command == lastCommand
            ? lastCommand.regenerated(requestId: UUID().uuidString.lowercased()) : lastCommand
        start(command)
    }

    private func start(_ command: StorylineGenerationCommand) {
        lastCommand = command
        recoveryTarget = nil
        cancel(Work.recovery)
        beginGenerating()
        let (requests, records, sessions, draftId) = (requests, records, sessions, draftId)
        launch(Work.generate) { [weak self] output throws(CancellationError) in
            // 앞서 시작한 임시 저장이 끝난 뒤 기록해야 저장이 생성 중 기록을 지우거나 덮지 않고 그 저장의 version을 씁니다.
            await sessions.settleSaves()
            let version = await sessions.serverDraftVersion
            // 응답을 잃어도 이어 가도록 보내기 전에 기록합니다. 기록하지 못하면 보내지 않습니다.
            guard await records.saveGenerating(draftId: draftId, command: command, serverDraftVersion: version) else {
                // 쓰지 못한 기록은 그 전 상태 그대로라 건드리지 않습니다.
                await self?.failGeneration(output: output, keepsRecord: true)
                return
            }
            let response = try await requests.generate(command)
            await self?.finishGeneration(command, response, output: output)
        }
    }

    private func beginGenerating() {
        isGenerating = true
        dispatch(.generationStarted(hasKeywords: true))
        let clock = clock
        launch(Work.delayHints, policy: .restart) { output throws(CancellationError) in
            var elapsed = Duration.zero
            for (count, time) in Self.delayHintTimes.enumerated() {
                try await clock.sleep(for: time - elapsed)
                elapsed = time
                await output.send(.delayHintReached(count + 1))
            }
        }
    }

    private func finishGeneration(
        _ command: StorylineGenerationCommand,
        _ response: DomainResult<StorylineGeneration>,
        output: MviOutput<StorylineEvent, StorylineEffect>
    ) async {
        // 취소된 작업의 늦은 응답이 그 뒤 시작한 생성의 상태를 덮지 않게 합니다.
        guard !Task.isCancelled else { return }
        switch response {
        case .success(let generation):
            await succeed(generation, command: command, output: output)
        case .failure(.server(status: 409, _, _)):
            // 같은 요청을 서버가 아직 만들고 있습니다. 생성 중으로 두고 복구 조회로 결과를 받습니다.
            recoveryTarget = command
            updateRecovery()
        case .failure(let error) where error.isContentRejected:
            await reject(command, output: output)
        case .failure(.network):
            // 서버가 받았을 수 있어 생성 중 기록을 남깁니다. 다시 열면 복구 조회합니다.
            await failGeneration(output: output, keepsRecord: true)
        case .failure:
            await failGeneration(output: output, keepsRecord: false)
        }
    }

    private func succeed(
        _ generation: StorylineGeneration,
        command: StorylineGenerationCommand,
        output: MviOutput<StorylineEvent, StorylineEffect>
    ) async {
        guard !Task.isCancelled else { return }
        isGenerating = false
        recoveryTarget = nil
        cancel(Work.delayHints)
        desiredRatings = [:]
        syncedRatings = [:]
        let progress = (result?.progress ?? CreationProgress()).forNewStorylines()
        let created = StorylineSessionResult(generation: generation, command: command, progress: progress)
        result = created
        output.send(.generated(generation, activeIndex: 0))
        // 결과는 기기에 남긴 것으로 봅니다. 서버 초안은 다음 사용자 저장이나 편집 뒤 백그라운드 저장에서 씁니다.
        if await records.saveResult(created, draftId: draftId, serverDraftVersion: sessions.serverDraftVersion) {
            sessions.markStorylinesSaved(draftId: draftId)
        }
    }

    /// 실패를 보입니다. 기록을 남기지 않으면 이전 결과가 있을 때 그 결과로 되돌리고 없으면 지웁니다.
    /// 복구 조회 안에서도 부르므로 복구 작업을 취소하지 않습니다. 조회는 이 뒤에 스스로 끝납니다.
    private func failGeneration(output: MviOutput<StorylineEvent, StorylineEffect>, keepsRecord: Bool) async {
        guard !Task.isCancelled else { return }
        isGenerating = false
        recoveryTarget = nil
        cancel(Work.delayHints)
        output.send(
            .generationFailed(previous: result?.generation, activeIndex: result?.progress.activeStorylineIndex ?? 0)
        )
        guard !keepsRecord else { return }
        await restoreRecord()
    }

    private func restoreRecord() async {
        if let result {
            _ = await records.saveResult(result, draftId: draftId, serverDraftVersion: sessions.serverDraftVersion)
        } else {
            _ = await records.removeDraftRecord(draftId: draftId)
        }
    }

    /// 내용 거절입니다. 기록을 이전 결과로 되돌리고 같은 초안의 키워드 단계로 돌아가 거절된 선택을 채웁니다.
    private func reject(_ command: StorylineGenerationCommand, output: MviOutput<StorylineEvent, StorylineEffect>) async
    {
        isGenerating = false
        recoveryTarget = nil
        cancel(Work.delayHints)
        output.send(.leaving)
        await restoreRecord()
        let draftId = draftId
        sessions.updateStorylines(nil, draftId: draftId)
        sessions.rejectKeywords(command.keywordSnapshot, draftId: draftId)
        output.emit(.restartAtKeyword(draftId: draftId, notFound: false))
    }

    // MARK: 복구 조회

    private func updateRecovery() {
        guard let target = recoveryTarget, isVisible, isForeground else {
            cancel(Work.recovery)
            return
        }
        guard !isRunning(Work.recovery) else { return }
        let (requests, clock) = (requests, clock)
        launch(Work.recovery) { [weak self] output throws(CancellationError) in
            while true {
                switch try await requests.creationStatus(requestId: target.requestId) {
                case .success(.pending), .failure(.network):
                    try await clock.sleep(for: Self.recoveryInterval)
                case .success(.storylines(let generation)):
                    await self?.succeed(generation, command: target, output: output)
                    return
                case .success(.failed), .success(.story), .failure:
                    await self?.failGeneration(output: output, keepsRecord: false)
                    return
                }
            }
        }
    }

    // MARK: 고르기

    private func selectTab(_ index: Int) {
        guard let generation = result?.generation, generation.storylines.indices.contains(index) else { return }
        analytics.track(.storylineTabSelected(creationId: generation.simpleCreationId, position: index))
        result?.progress.activeStorylineIndex = index
        dispatch(.tabSelected(index))
    }

    private func select() async {
        await awaitDispatchedEvents()
        guard !isGenerating, let generation = result?.generation, state.activeStoryline != nil else { return }
        let index = state.activeIndex
        analytics.track(.storylineOptionSelected(creationId: generation.simpleCreationId, position: index))
        result?.progress.selectedStorylineIndex = index
        emit(.openAdditionalInfo(draftId: draftId, storylineIndex: index))
    }

    // MARK: 평가

    private func toggleRating(_ rating: StorylineRating) async {
        await awaitDispatchedEvents()
        guard !isGenerating, let storyline = state.activeStoryline else { return }
        let id = storyline.id
        let next: StorylineRating? = desiredRatings[id] == rating ? nil : rating
        desiredRatings[id] = next
        dispatch(.ratingChanged(id, next))
        analytics.track(.storylineRatingClicked(storylineId: id, rating: rating, isActive: next != nil))
        scheduleRatingSync(id)
    }

    /// 마지막 누름 뒤 300ms 동안 다른 누름이 없으면 서버에 맞춥니다.
    private func scheduleRatingSync(_ id: Int64) {
        let clock = clock
        launch(Work.ratingDelay(id), policy: .restart) { [weak self] _ throws(CancellationError) in
            try await clock.sleep(for: Self.ratingSyncDelay)
            await self?.syncRating(id)
        }
    }

    /// 보내는 중이면 끝난 뒤 다시 맞춥니다. 진행 중 요청은 취소하지 않습니다.
    private func syncRating(_ id: Int64) {
        guard !isRunning(Work.ratingSync(id)) else { return }
        let desired = desiredRatings[id]
        guard desired != syncedRatings[id] else { return }
        let requests = requests
        launch(Work.ratingSync(id)) { [weak self] output throws(CancellationError) in
            let response = try await requests.rate(storylineId: id, rating: desired)
            await self?.ratingSynced(id, sent: desired, response: response, output: output)
        }
    }

    private func ratingSynced(
        _ id: Int64,
        sent: StorylineRating?,
        response: DomainResult<Void>,
        output: MviOutput<StorylineEvent, StorylineEffect>
    ) {
        guard !Task.isCancelled else { return }
        switch response {
        case .success:
            syncedRatings[id] = sent
            if desiredRatings[id] != sent { scheduleRatingSync(id) }
        case .failure:
            desiredRatings[id] = syncedRatings[id]
            output.send(.ratingChanged(id, syncedRatings[id]))
            output.emit(.ratingSyncFailed)
        }
    }
}

// MARK: 임시 저장

extension StorylineStore {
    private func handleDraft(_ intent: StorylineIntent) async {
        switch intent {
        case .retryLoad:
            guard state.phase == .loadFailed else { return }
            dispatch(.restoreRetried)
            launch(Work.restore) { [weak self] output throws(CancellationError) in
                await self?.restore(output: output)
            }
        case .saveDraft:
            await awaitDispatchedEvents()
            guard canSaveDraft else { return }
            saveDraft(notify: true)
        case .enteredBackground:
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

    /// 결과를 보이는 동안 마지막으로 남긴 뒤 바뀐 진행이 있고 잠겨 있지 않으면 누를 수 있습니다.
    public var canSaveDraft: Bool {
        state.phase == .loaded && state.draftSave.status == .idle && state.draftSave.conflictVersion == nil
            && sessions.hasUnsavedStorylines(draftId: draftId)
    }

    /// 사용자가 누른 저장만 버튼을 잠그고 결과를 알립니다. 백그라운드 저장은 실패와 충돌도 알리지 않습니다.
    private func saveDraft(notify: Bool, overwriting: Int64? = nil) {
        guard !isGenerating else { return }
        if notify { dispatch(.draftSaveChanged(DraftSaveState(status: .saving))) }
        saveCount += 1
        let (sessions, records, draftId, clock, analytics) = (sessions, records, draftId, clock, analytics)
        launch(Work.draftSave(saveCount)) { [weak self] output throws(CancellationError) in
            let result = await sessions.saveStorylines(draftId: draftId, storage: records, overwriting: overwriting)
            if case .saved = result { analytics.track(.createDraftSaved(step: "storyline-select")) }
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
}

// MARK: 선택한 키워드

extension StorylineStore {
    /// 마지막으로 보낸 요청의 키워드입니다. 첫 생성이 실패해 결과가 없어도 보입니다.
    private func showKeywords() {
        guard let command = lastCommand else { return }
        let ids = command.genreTagIds + ([command.protagonist] + command.supportingCharacters).flatMap(\.featureTagIds)
        if ids.allSatisfy({ sessions.tagNames[$0] != nil }) {
            dispatch(.keywordsSheetChanged(.loaded(Self.keywordGroups(command, names: sessions.tagNames))))
            return
        }
        dispatch(.keywordsSheetChanged(.loading))
        let catalog = catalog
        launch(Work.keywords, policy: .restart) { [weak self] output throws(CancellationError) in
            let tagResult = try await catalog.keywordTags()
            let genreResult = try await catalog.genres(query: "")
            guard case .success(let tagList) = tagResult, case .success(let genreCatalog) = genreResult else {
                await output.send(.keywordsSheetChanged(.failed))
                return
            }
            var names: [Int64: String] = [:]
            for tag in tagList { names[tag.id] = tag.name }
            for genre in genreCatalog.genres + genreCatalog.featured { names[genre.id] = genre.name }
            guard let merged = await self?.rememberTagNames(names) else { return }
            await output.send(.keywordsSheetChanged(.loaded(Self.keywordGroups(command, names: merged))))
        }
    }

    /// 마지막으로 보낸 요청의 장르 이름입니다. 첫 진입 안내 문구가 씁니다.
    public var tutorialGenres: [String] { CreateTutorialText.genres(of: lastCommand, names: sessions.tagNames) }

    private func rememberTagNames(_ names: [Int64: String]) -> [Int64: String] {
        sessions.rememberTagNames(names)
        return sessions.tagNames
    }

    /// 장르, 주인공, 주변 인물 순서의 묶음입니다. 인물 이름과 성별은 넣지 않고 비는 묶음은 뺍니다.
    nonisolated static func keywordGroups(
        _ command: StorylineGenerationCommand,
        names: [Int64: String]
    ) -> [StorylineKeywordGroup] {
        func labels(_ ids: [Int64], _ custom: [String]) -> [String] {
            ids.compactMap { names[$0] } + custom
        }
        var groups: [StorylineKeywordGroup] = []
        let genres = labels(command.genreTagIds, command.customGenreTags)
        if !genres.isEmpty { groups.append(.init(kind: .genre, names: genres)) }
        let protagonist = labels(command.protagonist.featureTagIds, command.protagonist.customTags)
        if !protagonist.isEmpty { groups.append(.init(kind: .protagonist, names: protagonist)) }
        let numbered = command.supportingCharacters.count > 1
        for (index, character) in command.supportingCharacters.enumerated() {
            let features = labels(character.featureTagIds, character.customTags)
            guard !features.isEmpty else { continue }
            groups.append(.init(kind: .supporting(number: numbered ? index + 1 : nil), names: features))
        }
        return groups
    }
}
