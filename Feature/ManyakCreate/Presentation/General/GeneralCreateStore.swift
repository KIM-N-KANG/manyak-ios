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
    case close
}

public enum GeneralCreateEffect: Sendable {
    case toast(String)
    case close
}

/// 일반 제작 폼입니다. 새 제작은 빈 입력으로, 제작 탭 카드로 이어서 열면 서버 초안을 읽어 엽니다.
///
/// 등록이 접수되면 입력과 저장을 잠급니다. 검수 결과 조회와 그 뒤 처리는 아직 하지 않습니다.
@MainActor
public final class GeneralCreateStore: MviStore<
    GeneralCreateIntent, GeneralCreateEvent, GeneralCreateState, GeneralCreateEffect
>
{
    static let acceptanceAttempts = 3
    static let acceptanceRetryDelay = Duration.seconds(1)

    private enum Work: Hashable {
        case load
        case genreSearch
        case image(GeneralImageSlot)
        case save
        case saveLock
        case submit
    }

    let draftId: String
    private let resume: Bool
    private let drafts: any GeneralDraftRequests
    private let stories: any GeneralStoryRequests
    private let records: any GeneralCreationRecords
    private let catalog: any KeywordCatalogSource
    private let analytics: any AnalyticsTracking
    private let clock: any AppClock
    private let saver: GeneralDraftSaver
    private let files = GeneralImageFiles()
    private var hasAppeared = false
    private var validationCount = 0
    private var genreCache: [(query: String, results: [Genre])] = []

    public convenience init(
        draftId: String,
        resume: Bool,
        client: AuthorizedHTTPClient,
        catalog: any KeywordCatalogSource,
        progress: CreationProgressRepository,
        analytics: any AnalyticsTracking,
        clock: any AppClock
    ) {
        self.init(
            draftId: draftId,
            resume: resume,
            drafts: StoryDraftAPI(client: client),
            stories: GeneralStoryAPI(client: client),
            records: progress,
            catalog: catalog,
            analytics: analytics,
            clock: clock
        )
    }

    init(
        draftId: String,
        resume: Bool,
        drafts: any GeneralDraftRequests,
        stories: any GeneralStoryRequests,
        records: any GeneralCreationRecords,
        catalog: any KeywordCatalogSource,
        analytics: any AnalyticsTracking,
        clock: any AppClock,
        initialState: GeneralCreateState = GeneralCreateState()
    ) {
        self.draftId = draftId
        self.resume = resume
        self.drafts = drafts
        self.stories = stories
        self.records = records
        self.catalog = catalog
        self.analytics = analytics
        self.clock = clock
        saver = GeneralDraftSaver(draftId: draftId, requests: drafts)
        super.init(initialState: initialState)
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
            analytics.track(.generalCreateViewed)
            load()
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
            launch(Work.submit) { [weak self] output throws(CancellationError) in
                guard let self else { return }
                let submission = await self.recordAcceptance(submissionId, ownerId: ownerId)
                await output.send(.submitFinished(submission, form: form))
            }
        case .close:
            emit(.close)
        }
    }

    // MARK: 열기

    private func load() {
        launch(Work.load, policy: .restart) {
            [weak self, catalog, drafts, draftId, resume] output throws(CancellationError) in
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

    private func handleGenre(_ intent: GeneralCreateIntent) async {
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
                let presign = try await stories.presign(kind: slot.kind, contentLength: data.count)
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

    // MARK: 임시 저장

    private func handleDraft(_ intent: GeneralCreateIntent) async {
        await awaitDispatchedEvents()
        switch intent {
        case .saveDraft:
            guard state.canSaveDraft else { return }
            save(state.form, manual: true)
        case .enteredBackground:
            // 백그라운드 저장은 알리지 않고 잠금도 두지 않습니다. 진행 중인 저장은 결과 알림과 충돌 확인을 잃지 않게 그대로 둡니다.
            guard state.isEditable, state.uploading.isEmpty, state.form.hasInput, state.form != state.savedForm,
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

extension GeneralCreateStore {
    // MARK: 등록

    private func submit() async {
        await awaitDispatchedEvents()
        guard state.canRegister, !isRunning(Work.submit) else { return }
        validationCount += 1
        if let first = state.firstError() {
            dispatch(.validationFailed(first, sequence: validationCount))
            return
        }
        // 제공 장르를 확인하지 못했거나 회원을 모르면 보내지 않습니다. 카탈로그는 다시 받습니다.
        guard state.genre.catalog != nil, let ownerId = records.memberId else {
            if state.genre.catalog == nil { await handleGenre(.retryGenres) }
            analytics.track(.generalCreateRegisterErrorShown(status: 0))
            emit(.toast(CreateText.text("general_editor_register_failed")))
            return
        }
        let form = state.form
        dispatch(.submitting)
        launch(Work.submit) { [weak self, stories, analytics, draftId] output throws(CancellationError) in
            guard let self else { return }
            await self.saver.suspend()
            let result = try await stories.register(GeneralStoryRequest(form: form, draftId: draftId))
            guard await self.records.memberId == ownerId else {
                // 기다리는 동안 다른 회원이 되었으면 이전 회원의 결과를 보이지 않고, 같은 입력을 다시 보내지 않게 잠가 둡니다.
                await output.send(.submitFinished(.uncertain, form: form))
                return
            }
            let submission: GeneralCreateState.Submission
            switch result {
            case .success(let submissionId):
                analytics.track(.generalCreateCompleted(submissionId: submissionId, form: form))
                submission = await self.recordAcceptance(submissionId, ownerId: ownerId)
            case .failure(let error):
                analytics.track(.generalCreateRegisterErrorShown(status: error.httpStatus))
                // 결과를 모르면 폼 위 안내가 남으므로 토스트를 겹쳐 띄우지 않습니다.
                submission = Self.isUncertain(error) ? .uncertain : .idle
                if submission == .idle { await output.emit(.toast(Self.failureText(error))) }
            }
            if submission == .idle { await self.saver.resume() }
            await output.send(.submitFinished(submission, form: form))
        }
    }

    /// 접수를 기기에 남깁니다. 실패하면 잠시 뒤 다시 시도하고 끝내 남기지 못하면 다시 시도할 수 있게 둡니다.
    private func recordAcceptance(_ submissionId: String, ownerId: String) async -> GeneralCreateState.Submission {
        for attempt in 1...Self.acceptanceAttempts {
            if await records.recordGeneralAcceptance(draftId: draftId, submissionId: submissionId, ownerId: ownerId) {
                emit(.toast(CreateText.text("general_editor_reviewing")))
                return .reviewing(submissionId: submissionId)
            }
            if attempt < Self.acceptanceAttempts { try? await clock.sleep(for: Self.acceptanceRetryDelay) }
        }
        return .acceptanceFailed(submissionId: submissionId)
    }

    private nonisolated static func failureText(_ error: DomainError) -> String {
        switch error {
        case .server(_, "IMAGES_TOO_LARGE", _): CreateText.text("general_editor_images_too_large")
        case .server(_, "UPLOAD_NOT_FOUND", _): CreateText.text("general_editor_upload_not_found")
        case .server(409, _, _): CreateText.text("general_editor_pending")
        default: CreateText.text("general_editor_register_failed")
        }
    }

    /// 요청이 서버에 닿았는지 모르는 실패입니다. 신규 등록은 자동으로 다시 보내지 않습니다.
    private nonisolated static func isUncertain(_ error: DomainError) -> Bool {
        switch error {
        case .network, .serialization: true
        case .server(let status, _, _): status >= 500
        default: false
        }
    }
}

extension DomainError {
    /// 분석에 싣는 HTTP 상태입니다. 응답이 없으면 0입니다.
    fileprivate var httpStatus: Int {
        if case .server(let status, _, _) = self { status } else { 0 }
    }
}
