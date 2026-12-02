import Foundation
import ManyakAnalytics
import ManyakCommon
import ManyakNetwork

public enum GeneralCreateIntent: Sendable {
    case appeared
    case retryLoad
    case selectTab(GeneralTab)
    case previous
    case next
    case edit(GeneralFieldTarget, String)
    case blur(GeneralFieldTarget)
    case setGender(GeneralFieldTarget, CharacterGender)
    case setRatio(Int)
    case setPublic(Bool)
    case addSupporting
    case addStart
    case addEnding(startId: String)
    case addEvent
    /// 지우기를 눌렀습니다. 입력이 있으면 확인을 띄웁니다.
    case remove(GeneralItemRef)
    case confirmRemoval
    case dismissRemoval
    case selectStart(String)
    case toggleCollapse(String)
    case toggleGenre(Int64)
    case searchGenres(String)
    case setGenreMenu(isOpen: Bool)
    case retryGenres
    /// 사진 선택기에서 고른 항목의 데이터를 읽는 함수입니다.
    case pickImage(GeneralImageSlot, load: @Sendable () async -> Data?)
    /// 자르기 창의 픽셀 영역입니다.
    case applyCrop(CGRect)
    case cancelCrop
    case removeImage(GeneralImageSlot)
    case saveDraft
    case resolveDraftConflict(overwrite: Bool)
    case enteredBackground
    case submit
    case retryAcceptance
    /// 화면이 보이는지와 앱이 앞에 있는지입니다. 둘 다일 때만 검수 결과를 조회합니다.
    case visibilityChanged(isVisible: Bool, isForeground: Bool)
    /// 헤더 닫기입니다. 잃거나 남는 내용이 있으면 확인을 띄웁니다.
    case close
    case confirmClose
    case dismissClose
}

public enum GeneralCreateEffect: Sendable {
    case toast(String)
    case close
    /// 신규 등록이 승인됐습니다. 만든 채팅이 있으면 그 위에 엽니다.
    case openStory(storyId: String, chatId: String?)
}

/// 일반 제작 폼입니다. 새 제작은 빈 입력으로, 제작 탭 카드로 이어서 열면 서버 초안을 읽어 엽니다.
/// 반려된 제출본의 재제출과 기존 스토리 수정도 같은 폼으로 엽니다.
///
/// 접수되면 입력을 잠그고 화면이 보이는 동안 검수 결과를 1초마다 조회합니다. 조회는 접수 시점부터 60초까지입니다.
@MainActor
public final class GeneralCreateStore: MviStore<
    GeneralCreateIntent, GeneralCreateEvent, GeneralCreateState, GeneralCreateEffect
>
{
    static let acceptanceAttempts = 3
    static let acceptanceRetryDelay = Duration.seconds(1)
    nonisolated static let reviewInterval = Duration.seconds(1)
    nonisolated static let reviewLimit = Duration.seconds(60)

    /// 결과를 기다리는 접수입니다. 조회는 화면이 보일 때만 돌고 상한은 접수 시점부터 잽니다.
    struct PendingReview {
        let submissionId: String
        let acceptedAt: ContinuousClock.Instant
        let ownerId: String
        /// 보낸 입력입니다. 사유 경로를 이 입력 기준으로 칸에 붙입니다.
        let submitted: GeneralRestoredForm
    }

    enum ReviewOutcome: Sendable {
        case finished(GeneralSubmission)
        case timedOut
    }

    enum Work: Hashable {
        case load
        case genreSearch
        case image(GeneralImageSlot)
        case save
        case saveLock
        case submit
        case review
        case approve
    }

    let entry: GeneralFormEntry
    let draftId: String
    private let drafts: any GeneralDraftRequests
    let stories: any GeneralStoryRequests
    let records: any GeneralCreationRecords
    let catalog: any KeywordCatalogSource
    let chats: (any ChatStarter)?
    let watch: GeneralReviewWatch?
    let analytics: any AnalyticsTracking
    let clock: any AppClock
    let saver: GeneralDraftSaver
    private let files = GeneralImageFiles()
    private var hasAppeared = false
    var validationCount = 0
    private var genreCache: [(query: String, results: [Genre])] = []
    private(set) var isVisible = false
    private(set) var isForeground = true
    var pendingReview: PendingReview?
    var watchedSubmissionId: String?
    /// 신규 등록이 접수된 때입니다. 접수를 기기에 남기지 못해 다시 시도할 때 조회 상한의 기준입니다.
    var acceptedAt: ContinuousClock.Instant?

    public convenience init(
        entry: GeneralFormEntry,
        client: AuthorizedHTTPClient,
        catalog: any KeywordCatalogSource,
        progress: CreationProgressRepository,
        chats: any ChatStarter,
        watch: GeneralReviewWatch,
        analytics: any AnalyticsTracking,
        clock: any AppClock
    ) {
        self.init(
            entry: entry,
            drafts: StoryDraftAPI(client: client),
            stories: GeneralStoryAPI(client: client),
            records: progress,
            catalog: catalog,
            chats: chats,
            watch: watch,
            analytics: analytics,
            clock: clock
        )
    }

    init(
        entry: GeneralFormEntry,
        drafts: any GeneralDraftRequests,
        stories: any GeneralStoryRequests,
        records: any GeneralCreationRecords,
        catalog: any KeywordCatalogSource,
        chats: (any ChatStarter)? = nil,
        watch: GeneralReviewWatch? = nil,
        analytics: any AnalyticsTracking,
        clock: any AppClock,
        initialState: GeneralCreateState = GeneralCreateState()
    ) {
        self.entry = entry
        draftId = if case .create(let draftId, _) = entry { draftId } else { "" }
        self.drafts = drafts
        self.stories = stories
        self.records = records
        self.catalog = catalog
        self.chats = chats
        self.watch = watch
        self.analytics = analytics
        self.clock = clock
        saver = GeneralDraftSaver(draftId: draftId, requests: drafts)
        var state = initialState
        state.mode = entry.mode
        super.init(initialState: state)
    }

    // 닫힌 화면의 Store가 사라짐 알림을 처리하기 전에 해제되면 앞쪽 알림이 계속 숨겨지므로 여기서 관찰을 끝냅니다.
    isolated deinit {
        if let watchedSubmissionId { watch?.end(watchedSubmissionId) }
    }

    public override nonisolated static func reduce(
        _ state: GeneralCreateState,
        _ event: GeneralCreateEvent
    ) -> GeneralCreateState {
        GeneralCreateReducer.reduce(state, event)
    }

    /// 업로드가 끝나야 임시 저장 버튼을 누를 수 있습니다.
    public var canSaveDraft: Bool { state.canSaveDraft }

    // 의도마다 한 줄 분기라 나누면 오히려 따라가기 어렵습니다.
    // swiftlint:disable:next cyclomatic_complexity
    public override func handle(_ intent: GeneralCreateIntent) async {
        switch intent {
        case .appeared:
            guard !hasAppeared else { return }
            hasAppeared = true
            switch entry {
            case .create: analytics.track(.generalCreateViewed)
            case .resubmission: break
            case .edit(let storyId): analytics.track(.storyEditViewed(storyId: storyId))
            }
            load()
        case .visibilityChanged(let isVisible, let isForeground):
            self.isVisible = isVisible
            self.isForeground = isForeground
            updateReviewPolling()
        case .retryLoad:
            dispatch(.reloading)
            load()
        case .selectTab(let tab):
            dispatch(.tabSelected(tab))
        case .previous, .next:
            await awaitDispatchedEvents()
            let step = if case .next = intent { 1 } else { -1 }
            if let tab = GeneralTab(rawValue: state.tab.rawValue + step) { dispatch(.tabSelected(tab)) }
        case .edit(let target, let text):
            dispatch(.edited(target, text))
        case .blur(let target):
            dispatch(.blurred(target))
        case .setGender(let target, let gender):
            dispatch(.genderSet(target, gender))
        case .setRatio(let ratio):
            dispatch(.ratioSet(ratio))
        case .setPublic(let isPublic):
            dispatch(.publicSet(isPublic))
        case .addSupporting:
            dispatch(.supportingAdded(GeneralCharacter()))
        case .addStart:
            dispatch(.startAdded(GeneralStartSetting()))
        case .addEnding(let startId):
            dispatch(.endingAdded(GeneralEnding(), startId: startId))
        case .addEvent:
            dispatch(.eventAdded(GeneralMainEvent()))
        case .remove, .confirmRemoval, .dismissRemoval:
            await handleRemoval(intent)
        case .selectStart(let id):
            dispatch(.startSelected(id))
        case .toggleCollapse(let id):
            dispatch(.collapseToggled(id))
        case .toggleGenre, .searchGenres, .setGenreMenu, .retryGenres:
            await handleGenre(intent)
        case .pickImage, .applyCrop, .cancelCrop, .removeImage:
            await handleImage(intent)
        case .saveDraft, .resolveDraftConflict, .enteredBackground:
            await handleDraft(intent)
        case .submit:
            await submit()
        case .retryAcceptance:
            await awaitDispatchedEvents()
            guard case .acceptanceFailed(let submissionId) = state.submission, let ownerId = records.memberId,
                !isRunning(Work.submit)
            else { return }
            let form = state.form
            let acceptedAt = acceptedAt ?? clock.continuousNow()
            launch(Work.submit) { [weak self] output throws(CancellationError) in
                guard let self else { return }
                let submission = await self.recordAcceptance(submissionId, ownerId: ownerId)
                await output.send(.submitFinished(submission, form: form))
                if case .reviewing = submission {
                    await self.beginReview(submissionId, acceptedAt: acceptedAt, ownerId: ownerId, form: form)
                }
            }
        case .close, .confirmClose, .dismissClose:
            await handleClose(intent)
        }
    }

    // MARK: 열기

    private func load() {
        switch entry {
        case .create(_, let resume): loadDraft(resume: resume)
        case .resubmission(let submissionId): loadSubmission(submissionId)
        case .edit(let storyId): loadEdit(storyId)
        }
    }

    private func loadDraft(resume: Bool) {
        launch(Work.load, policy: .restart) {
            [weak self, catalog, drafts, draftId] output throws(CancellationError) in
            async let catalogResult = catalog.genres(query: "")
            if !resume {
                let loaded = try? await catalogResult.get()
                await output.send(.catalogLoaded(loaded))
                await output.send(.opened(GeneralStoryForm(), saved: false))
                return
            }
            let detail = try await drafts.generalDraft(id: draftId)
            let loaded = try? await catalogResult.get()
            await output.send(.catalogLoaded(loaded))
            switch detail {
            case .success(let detail):
                guard let form = detail.payload.resolvedForm(catalog: loaded) else {
                    // 장르를 잃은 채 다시 저장하지 않도록 열지 않습니다.
                    await output.send(.loadFailed)
                    return
                }
                await self?.saver.opened(form, version: detail.version)
                await output.send(.opened(form, saved: true))
            case .failure(.server(status: 404, _, _)):
                await output.emit(.toast(CreateText.text("general_editor_draft_not_found")))
                await output.send(.opened(GeneralStoryForm(), saved: false))
            case .failure:
                await output.send(.loadFailed)
            }
        }
    }

    // MARK: 항목

    private func handleRemoval(_ intent: GeneralCreateIntent) async {
        await awaitDispatchedEvents()
        switch intent {
        case .remove(let item):
            guard state.isEditable else { return }
            if state.form.hasInput(item) {
                dispatch(.removalRequested(item))
            } else {
                removeItem(item)
            }
        case .confirmRemoval:
            if let item = state.pendingRemoval { removeItem(item) }
        case .dismissRemoval:
            dispatch(.removalRequested(nil))
        default:
            break
        }
    }

    private func removeItem(_ item: GeneralItemRef) {
        if case .supporting(let id) = item, state.isEditable, state.form.supporting.count > 1 {
            // 지운 인물의 업로드는 결과를 버리고 파일도 지웁니다.
            cancel(Work.image(.character(id)))
            files.release(.character(id))
        }
        dispatch(.removed(item))
    }

    // MARK: 장르

    func handleGenre(_ intent: GeneralCreateIntent) async {
        switch intent {
        case .toggleGenre(let id):
            await awaitDispatchedEvents()
            guard let genre = state.genre.catalog?.genre(id) else { return }
            cancel(Work.genreSearch)
            dispatch(.genreToggled(genre, fromMenu: state.genre.menuOpen))
        case .searchGenres(let query):
            searchGenres(String(query.prefix(KeywordState.genreQueryMax)))
        case .setGenreMenu(let isOpen):
            dispatch(.genreMenuChanged(isOpen))
            if isOpen {
                await awaitDispatchedEvents()
                searchGenres(state.genre.query, delay: false)
            } else {
                cancel(Work.genreSearch)
            }
        case .retryGenres:
            await awaitDispatchedEvents()
            if state.genre.catalog == nil {
                launch(Work.load) { [catalog] output throws(CancellationError) in
                    await output.send(.catalogLoaded(try? await catalog.genres(query: "").get()))
                }
            } else {
                searchGenres(state.genre.query, delay: false)
            }
        default:
            break
        }
    }

    private func searchGenres(_ query: String, delay: Bool = true) {
        dispatch(.genreQueryChanged(query))
        if query.isEmpty {
            cancel(Work.genreSearch)
            if let genres = state.genre.catalog?.genres {
                dispatch(.genreSearchFinished(query: query, results: genres))
                return
            }
        }
        let cached = genreCache.first { $0.query == query }?.results
        launch(Work.genreSearch, policy: .restart) { [weak self, catalog, clock] output throws(CancellationError) in
            if delay { try await clock.sleep(for: KeywordStore.genreSearchDelay) }
            if let cached {
                await output.send(.genreSearchFinished(query: query, results: cached))
                return
            }
            let loading = Task {
                try? await clock.sleep(for: KeywordStore.genreLoadingDelay)
                guard !Task.isCancelled else { return }
                await output.send(.genreSearchLoading(query: query))
            }
            defer { loading.cancel() }
            let results = try? await catalog.genres(query: query).get().genres
            if let results { await self?.cacheGenres(query: query, results: results) }
            await output.send(.genreSearchFinished(query: query, results: results))
        }
    }

    private func cacheGenres(query: String, results: [Genre]) {
        genreCache.removeAll { $0.query == query }
        genreCache.append((query, results))
        if genreCache.count > KeywordStore.genreCacheLimit { genreCache.removeFirst() }
    }

    // MARK: 이미지

    private func handleImage(_ intent: GeneralCreateIntent) async {
        await awaitDispatchedEvents()
        switch intent {
        case .pickImage(let slot, let load):
            guard state.isEditable, !state.uploading.contains(slot) else { return }
            dispatch(.imagePreparing(slot))
            launch(Work.image(slot), policy: .restart) { output throws(CancellationError) in
                let data = await load()
                if Task.isCancelled { throw CancellationError() }
                let source = await Self.prepare(data, kind: slot.kind)
                await output.send(.imagePrepared(slot, source))
            }
        case .applyCrop(let rect):
            guard let request = state.cropping else { return }
            dispatch(.uploadStarted(request.slot))
            upload(request, rect: rect)
        case .cancelCrop:
            dispatch(.cropCancelled)
        case .removeImage(let slot):
            guard state.isEditable, !state.uploading.contains(slot) else { return }
            files.release(slot)
            dispatch(.imageRemoved(slot))
        default:
            break
        }
    }

    /// 이미지 자리가 아직 폼에 있는지입니다. 지운 인물의 자리는 없습니다.
    private func hasSlot(_ slot: GeneralImageSlot) -> Bool {
        if case .character(let id) = slot { state.form.supporting(id) != nil } else { true }
    }

    private nonisolated static func prepare(_ data: Data?, kind: GeneralImageKind) async -> GeneralImageSource? {
        data.flatMap { GeneralImageProcessing.prepare($0, kind: kind) }
    }

    private nonisolated static func crop(_ source: GeneralImageSource, rect: CGRect) async -> Data? {
        GeneralImageProcessing.crop(source, rect: rect)
    }

    /// 자르고 임시 파일에 쓴 뒤 presign과 PUT으로 올립니다. 실패하면 이전 이미지를 그대로 두고 파일을 지웁니다.
    private func upload(_ request: GeneralCropRequest, rect: CGRect) {
        let slot = request.slot
        let storyId: String? = if case .edit(let storyId) = entry { storyId } else { nil }
        launch(Work.image(slot), policy: .restart) { [weak self, stories] output throws(CancellationError) in
            guard let data = await Self.crop(request.source, rect: rect) else {
                await output.send(.uploadFinished(slot, nil))
                await output.emit(.toast(CreateText.text("general_image_invalid")))
                return
            }
            guard let file = await self?.files.write(data) else {
                await output.send(.uploadFinished(slot, nil))
                await output.emit(.toast(CreateText.text("general_editor_upload_failed")))
                return
            }
            var image: GeneralStoryImage?
            do {
                let presign = try await stories.presign(kind: slot.kind, contentLength: data.count, storyId: storyId)
                if case .success(let target) = presign, let url = URL(string: target.uploadUrl),
                    case .success = try await stories.upload(data, to: url)
                {
                    image = GeneralStoryImage(objectKey: target.objectKey, localFile: file)
                }
            } catch {
                // 자리를 지워 취소한 업로드의 파일은 바로 지웁니다.
                await self?.files.discard(file)
                throw CancellationError()
            }
            if image != nil, await self?.hasSlot(slot) == true {
                await self?.files.adopt(file, for: slot)
            } else if image != nil {
                // 올리는 사이 인물을 지웠으면 쓸 곳이 없으니 파일을 바로 지웁니다.
                await self?.files.discard(file)
            } else {
                await self?.files.discard(file)
                await output.emit(.toast(CreateText.text("general_editor_upload_failed")))
            }
            await output.send(.uploadFinished(slot, image))
        }
    }
}

// MARK: 임시 저장

extension GeneralCreateStore {
    private func handleDraft(_ intent: GeneralCreateIntent) async {
        await awaitDispatchedEvents()
        switch intent {
        case .saveDraft:
            guard state.canSaveDraft else { return }
            save(state.form, manual: true)
        case .enteredBackground:
            // 백그라운드 저장은 알리지 않고 잠금도 두지 않습니다. 진행 중인 저장은 결과 알림과 충돌 확인을 잃지 않게 그대로 둡니다.
            guard state.mode == .create, state.isEditable, state.uploading.isEmpty, state.form.hasInput,
                state.form != state.savedForm,
                !isRunning(Work.save)
            else { return }
            save(state.form, manual: false)
        case .resolveDraftConflict(let overwrite):
            guard let version = state.draftSave.conflictVersion else { return }
            dispatch(.draftConflictDismissed)
            if overwrite { save(state.form, manual: true, overwriting: version) }
        default:
            break
        }
    }

    private func save(_ form: GeneralStoryForm, manual: Bool, overwriting: Int64? = nil) {
        if manual { dispatch(.draftSaving) }
        launch(Work.save, policy: .restart) { [weak self, clock, records, draftId] output throws(CancellationError) in
            guard let self else { return }
            let ownerId = await records.memberId
            // 접수한 초안 ID에는 늦게 저장하지 않습니다.
            let result = await self.saver.save(form, overwriting: overwriting) {
                await records.isGeneralDraftAccepted(draftId) == false
            }
            guard await records.memberId == ownerId else {
                // 기다리는 사이 다른 회원이 되었으면 결과는 알리지 않고 저장 중 표시만 풉니다.
                await output.send(.draftSaved(.failed(.general), form: form, manual: manual))
                return
            }
            await output.send(.draftSaved(result, form: form, manual: manual))
            guard manual else { return }
            if let notice = DraftSaveState.after(result).notice {
                await output.emit(.toast(notice.text))
            }
            if case .saved = result {
                await self.launchSaveLock(clock: clock)
            }
        }
    }

    private func launchSaveLock(clock: any AppClock) {
        launch(Work.saveLock, policy: .restart) { output throws(CancellationError) in
            try await clock.sleep(for: DraftSaveState.lockDuration)
            await output.send(.draftLockEnded)
        }
    }
}
