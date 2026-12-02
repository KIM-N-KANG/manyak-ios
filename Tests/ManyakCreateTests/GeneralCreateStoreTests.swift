import Foundation
import ManyakTesting
import Synchronization
import Testing

@testable import ManyakCommon
@testable import ManyakCreate

@MainActor
@Suite("일반 제작 Store")
struct GeneralCreateStoreTests {
    private let drafts = FakeGeneralDrafts()
    private let stories = FakeGeneralStories()
    private let records = FakeGeneralRecords()
    private let catalog = FakeKeywordCatalog()
    private let analytics = CreateAnalyticsLog()
    private let clock = ManualClock()

    private func makeStore(resume: Bool = false) -> (GeneralCreateStore, CreateCollectedEffects<GeneralCreateEffect>) {
        let store = GeneralCreateStore(
            draftId: "d1",
            resume: resume,
            drafts: drafts,
            stories: stories,
            records: records,
            catalog: catalog,
            analytics: analytics,
            clock: clock
        )
        return (store, CreateCollectedEffects(store.effects()))
    }

    /// 서버 초안으로 채운 입력을 연 Store입니다.
    private func openedStore(
        _ form: GeneralStoryForm = validForm
    ) async -> (GeneralCreateStore, CreateCollectedEffects<GeneralCreateEffect>) {
        drafts.detail = .success(
            GeneralDraftDetail(
                version: 3,
                payload: GeneralDraftPayload(json: GeneralDraftPayload.json(form), imageURLs: [:])
            )
        )
        let (store, effects) = makeStore(resume: true)
        store.send(.appeared)
        _ = await waitUntil { store.state.phase == .editing && store.state.genre.catalog != nil }
        return (store, effects)
    }

    @Test("새 제작은 빈 입력으로 열고 서버 초안을 읽지 않는다")
    func opensEmpty() async {
        let (store, _) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { store.state.phase == .editing })
        #expect(store.state.form.title.isEmpty)
        #expect(drafts.detailCount == 0)
        #expect(analytics.names == ["client_generalCreate_viewed"])
    }

    @Test("빈 입력으로 등록하면 보내지 않고 첫 오류 탭과 칸으로 옮긴다")
    func submitEmpty() async {
        let (store, _) = makeStore()
        store.send(.appeared)
        _ = await waitUntil { store.state.phase == .editing }
        store.send(.selectTab(.publish))
        store.send(.submit)
        #expect(await waitUntil { store.state.scrollRequest != nil })
        #expect(store.state.tab == .profile)
        #expect(store.state.scrollRequest?.target == GeneralFieldTarget(.title))
        #expect(store.state.errorTabs.contains(.publish))
        #expect(stories.registered.isEmpty)
    }

    @Test("등록이 접수되면 접수를 남기고 입력을 잠근다")
    func submitAccepted() async {
        let (store, effects) = await openedStore()
        #expect(store.state.form.title == Self.validForm.title)
        store.send(.submit)
        #expect(await waitUntil { store.state.submission == .reviewing(submissionId: "s1") })
        #expect(stories.registered.count == 1)
        #expect(stories.registered.first?.draftId == "d1")
        #expect(records.accepted == ["d1"])
        #expect(!store.state.isEditable)
        #expect(await waitUntil { effects.toasts == [CreateText.text("general_editor_reviewing")] })
        #expect(analytics.names.last == "client_generalCreate_completed")
        store.send(.submit)
        store.send(.edit(GeneralFieldTarget(.title), "바뀐 제목"))
        #expect(await waitUntil { store.state.form.title == Self.validForm.title })
        #expect(stories.registered.count == 1)
    }

    @Test("응답을 받지 못하면 접수 여부를 모른다고 두고 다시 보내지 않는다")
    func submitUncertain() async {
        stories.registerResult = .failure(.network)
        let (store, effects) = await openedStore()
        store.send(.submit)
        #expect(await waitUntil { store.state.submission == .uncertain })
        #expect(effects.toasts.isEmpty)
        #expect(!store.state.canRegister)
        #expect(store.state.canChangeTab)
        store.send(.submit)
        store.send(.selectTab(.events))
        #expect(await waitUntil { store.state.tab == .events })
        #expect(stories.registered.count == 1)
        #expect(analytics.names.last == "client_generalCreate_registerError_shown")
    }

    @Test("검증 실패 응답은 입력을 다시 열어 둔다")
    func submitRejected() async {
        stories.registerResult = .failure(.server(status: 400, code: "UPLOAD_NOT_FOUND", requestId: nil))
        let (store, effects) = await openedStore()
        store.send(.submit)
        #expect(await waitUntil { !effects.toasts.isEmpty })
        #expect(await waitUntil { store.state.submission == .idle })
        #expect(effects.toasts == [CreateText.text("general_editor_upload_not_found")])
        #expect(store.state.isEditable)
        store.send(.edit(GeneralFieldTarget(.title), "고친 제목"))
        store.send(.saveDraft)
        #expect(await waitUntil { drafts.savedBodies.last?.title == "고친 제목" })
    }

    @Test("등록은 진행 중인 임시 저장이 끝난 뒤 보내고 그 사이 시작한 저장은 보내지 않는다")
    func submitWaitsForSave() async {
        let (store, _) = await openedStore()
        store.send(.edit(GeneralFieldTarget(.title), "다른 제목"))
        drafts.gate.hold()
        store.send(.saveDraft)
        #expect(await waitUntil { drafts.savedBodies.count == 1 })
        store.send(.submit)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(stories.registered.isEmpty)
        drafts.gate.release()
        #expect(await waitUntil { store.state.submission == .reviewing(submissionId: "s1") })
        #expect(stories.registered.first?.title == "다른 제목")
        #expect(drafts.savedBodies.count == 1)
    }

    @Test("등록을 기다리는 사이 회원이 바뀌면 결과를 남기지 않고 다시 보내지 않게 잠근다")
    func submitMemberChanged() async {
        let (store, effects) = await openedStore()
        stories.gate.hold()
        store.send(.submit)
        #expect(await waitUntil { stories.registered.count == 1 })
        records.memberId = "b"
        stories.gate.release()
        #expect(await waitUntil { store.state.submission == .uncertain })
        #expect(records.accepted.isEmpty)
        #expect(effects.toasts.isEmpty)
    }

    @Test("회원을 모르면 등록을 보내지 않고 알린다")
    func submitWithoutMember() async {
        let (store, effects) = await openedStore()
        records.memberId = nil
        store.send(.submit)
        #expect(await waitUntil { effects.toasts == [CreateText.text("general_editor_register_failed")] })
        #expect(stories.registered.isEmpty)
        #expect(store.state.submission == .idle)
        #expect(analytics.names.last == "client_generalCreate_registerError_shown")
    }

    @Test("수동 저장 중에 백그라운드로 가도 수동 저장의 결과 알림을 지킨다")
    func backgroundKeepsManualSave() async {
        let (store, effects) = await openedStore()
        store.send(.edit(GeneralFieldTarget(.title), "다른 제목"))
        drafts.gate.hold()
        store.send(.saveDraft)
        #expect(await waitUntil { drafts.savedBodies.count == 1 })
        store.send(.enteredBackground)
        drafts.gate.release()
        #expect(await waitUntil { store.state.draftSave.status == .saved })
        #expect(await waitUntil { effects.toasts == [DraftSaveNotice.saved.text] })
        #expect(drafts.savedBodies.count == 1)
    }

    @Test("접수를 남기지 못하면 두 번 더 시도한 뒤 남기기만 다시 시도할 수 있다")
    func acceptanceRetry() async {
        records.recordResults = [false, false, false]
        let (store, effects) = await openedStore()
        store.send(.submit)
        for _ in 1..<GeneralCreateStore.acceptanceAttempts {
            #expect(await waitUntil { clock.pendingSleepCount > 0 })
            clock.advance(by: GeneralCreateStore.acceptanceRetryDelay)
        }
        #expect(await waitUntil { store.state.submission == .acceptanceFailed(submissionId: "s1") })
        #expect(records.recordCalls == 3)
        #expect(effects.toasts.isEmpty)
        store.send(.retryAcceptance)
        #expect(await waitUntil { store.state.submission == .reviewing(submissionId: "s1") })
        #expect(records.recordCalls == 4)
        #expect(stories.registered.count == 1)
    }

    @Test("업로드가 실패하면 이전 이미지를 두고 알린다")
    func uploadFails() async throws {
        let jpeg = try #require(GeneralStoryFormTests.jpeg(width: 600, height: 800))
        var form = Self.validForm
        form.cover = GeneralStoryImage(objectKey: "old")
        let (store, effects) = await openedStore(form)
        stories.presignResult = .failure(.network)
        store.send(.pickImage(.cover) { jpeg })
        #expect(await waitUntil { store.state.cropping != nil })
        store.send(.applyCrop(CGRect(x: 0, y: 0, width: 600, height: 800)))
        #expect(await waitUntil { !effects.toasts.isEmpty })
        #expect(await waitUntil { store.state.uploading.isEmpty })
        #expect(effects.toasts == [CreateText.text("general_editor_upload_failed")])
        #expect(store.state.form.cover?.objectKey == "old")
        #expect(stories.uploads == 0)
    }

    @Test("고른 이미지를 잘라 올리면 받은 object key로 바꾼다")
    func uploadSucceeds() async throws {
        let jpeg = try #require(GeneralStoryFormTests.jpeg(width: 600, height: 800))
        let (store, _) = await openedStore()
        store.send(.pickImage(.cover) { jpeg })
        #expect(await waitUntil { store.state.cropping != nil })
        store.send(.applyCrop(CGRect(x: 0, y: 0, width: 600, height: 800)))
        #expect(await waitUntil { store.state.form.cover?.objectKey == "uploaded" })
        #expect(store.state.cropping == nil)
        #expect(stories.uploads == 1)
        if let file = store.state.form.cover?.localFile {
            #expect(FileManager.default.fileExists(atPath: file.path))
        }
        store.send(.removeImage(.cover))
        #expect(await waitUntil { store.state.form.cover == nil })
    }

    @Test("이미지가 아니면 자르기를 열지 않고 칸 아래 안내를 보인다")
    func invalidImage() async {
        let (store, _) = await openedStore()
        store.send(.pickImage(.cover) { Data("GIF89a".utf8) })
        #expect(await waitUntil { store.state.invalidImages.contains(.cover) })
        #expect(store.state.cropping == nil)
    }

    @Test("임시 저장은 연 초안의 version을 기준으로 보내고 충돌하면 서버 version으로 확인을 띄운다")
    func saveConflict() async {
        let (store, effects) = await openedStore()
        store.send(.edit(GeneralFieldTarget(.title), "다른 제목"))
        drafts.saveResults = [.failure(.server(status: 409, code: "DRAFT_VERSION_CONFLICT", requestId: nil))]
        drafts.detail = .success(
            GeneralDraftDetail(
                version: 7,
                payload: GeneralDraftPayload(json: GeneralDraftPayload.json(Self.validForm), imageURLs: [:])
            )
        )
        store.send(.saveDraft)
        #expect(await waitUntil { store.state.draftSave.conflictVersion == 7 })
        #expect(drafts.savedBodies.first?.baseVersion == 3)
        store.send(.resolveDraftConflict(overwrite: true))
        #expect(await waitUntil { store.state.draftSave.status == .saved })
        #expect(drafts.savedBodies.last?.baseVersion == 7)
        #expect(drafts.savedBodies.last?.title == "다른 제목")
        #expect(await waitUntil { effects.toasts == [DraftSaveNotice.saved.text] })
    }

    @Test("접수한 초안 ID에는 임시 저장을 보내지 않는다")
    func saveAfterAcceptance() async {
        let (store, _) = await openedStore()
        records.acceptedValue = true
        store.send(.edit(GeneralFieldTarget(.title), "다른 제목"))
        store.send(.saveDraft)
        #expect(await waitUntil { store.state.draftSave.status == .idle && records.acceptedChecks > 0 })
        #expect(drafts.savedBodies.isEmpty)
    }

    @Test("이어서 연 초안이 없으면 알리고 빈 입력으로 연다")
    func resumeNotFound() async {
        drafts.detail = .failure(.server(status: 404, code: "DRAFT_NOT_FOUND", requestId: nil))
        let (store, effects) = makeStore(resume: true)
        store.send(.appeared)
        #expect(await waitUntil { store.state.phase == .editing })
        #expect(store.state.form.title.isEmpty)
        #expect(await waitUntil { effects.toasts == [CreateText.text("general_editor_draft_not_found")] })
    }

    @Test("제공 장르 ID를 풀 카탈로그가 없으면 열지 않고 다시 시도로 연다")
    func resumeNeedsCatalog() async {
        catalog.failsAll = true
        drafts.detail = .success(
            GeneralDraftDetail(
                version: 1,
                payload: GeneralDraftPayload(
                    json: .object([
                        "genres": .object(["selected": .array([.object(["kind": .string("tag"), "id": .number(4)])])])
                    ]),
                    imageURLs: [:]
                )
            )
        )
        let (store, _) = makeStore(resume: true)
        store.send(.appeared)
        #expect(await waitUntil { store.state.phase == .loadFailed })
        catalog.failsAll = false
        store.send(.retryLoad)
        #expect(await waitUntil { store.state.phase == .editing })
        #expect(store.state.form.genres == ["괴담"])
    }

    @Test("입력이 있는 항목은 지우기 전에 확인한다")
    func removalConfirm() async {
        let (store, _) = await openedStore()
        let id = Self.validForm.supporting[1].id
        store.send(.remove(.supporting(id)))
        #expect(await waitUntil { store.state.pendingRemoval == .supporting(id) })
        store.send(.confirmRemoval)
        #expect(await waitUntil { store.state.form.supporting.count == 1 })
        store.send(.addSupporting)
        #expect(await waitUntil { store.state.form.supporting.count == 2 })
        let added = store.state.form.supporting[1].id
        store.send(.remove(.supporting(added)))
        #expect(await waitUntil { store.state.form.supporting.count == 1 })
        #expect(store.state.pendingRemoval == nil)
    }

    @Test("열어 둔 초안이 다른 곳에서 지워졌으면 같은 ID로 새로 쓰고, 멈춘 뒤에는 보내지 않는다")
    func saverRecreatesAndSuspends() async {
        let saver = GeneralDraftSaver(draftId: "d1", requests: drafts)
        saver.opened(Self.validForm, version: 3)
        var form = Self.validForm
        form.title = "다른 제목"
        drafts.saveResults = [.failure(.server(status: 400, code: "INVALID_REQUEST", requestId: nil))]
        drafts.detail = .failure(.server(status: 404, code: "DRAFT_NOT_FOUND", requestId: nil))
        #expect(await saver.save(form) == .saved(serverDraftVersion: 12))
        #expect(drafts.savedBodies.map(\.baseVersion) == [3, nil])
        #expect(await saver.save(form) == .saved(serverDraftVersion: 12))
        #expect(drafts.savedBodies.count == 2)
        await saver.suspend()
        form.title = "또 다른 제목"
        #expect(await saver.save(form) == .failed(.general))
        #expect(await saver.save(form) { false } == .failed(.general))
        #expect(drafts.savedBodies.count == 2)
        saver.resume()
        #expect(await saver.save(form) { false } == .failed(.general))
        #expect(await saver.save(form) == .saved(serverDraftVersion: 13))
    }

    static let validForm: GeneralStoryForm = {
        var form = GeneralStoryForm()
        form.title = "노선도에 없는 역"
        form.oneLineIntro = "막차에서 내린 곳은 없는 역이었다."
        form.world = "막차가 끊긴 뒤에만 불이 켜지는 역이다."
        form.progression = "역무실과 보관소를 차례로 탐색한다."
        form.protagonist.name = "윤해솔"
        form.protagonist.gender = .female
        form.protagonist.feature = "막차에서 잘못 내린 회사원이다."
        form.supporting[0].name = "도하람"
        form.supporting[0].gender = .male
        var second = GeneralCharacter()
        second.name = "서은결"
        second.gender = .female
        form.supporting.append(second)
        form.startSettings[0].name = "불 꺼진 승강장"
        form.startSettings[0].prologue = "막차 문이 닫히는 소리에 잠에서 깼다."
        form.startSettings[0].situation = "보관소 창구에만 불이 켜져 있다."
        form.startSettings[0].suggestedInputs = ["창구로 간다", "계단을 찾는다", "전화를 본다"]
        form.genres = ["괴담"]
        return form
    }()
}

extension CreateCollectedEffects where Effect == GeneralCreateEffect {
    var toasts: [String] {
        received.compactMap { if case .toast(let text) = $0 { text } else { nil } }
    }
}

final class FakeGeneralDrafts: GeneralDraftRequests {
    private struct State {
        var detail: DomainResult<GeneralDraftDetail> = .failure(.network)
        var detailCount = 0
        var saveResults: [DomainResult<Int64>] = []
        var savedBodies: [GeneralDraftSaveBody] = []
    }

    private let state = Mutex(State())
    /// 저장 응답을 붙잡아 둡니다.
    let gate = FakeGate()
    var detail: DomainResult<GeneralDraftDetail> {
        get { state.withLock { $0.detail } }
        set { state.withLock { $0.detail = newValue } }
    }
    var saveResults: [DomainResult<Int64>] {
        get { state.withLock { $0.saveResults } }
        set { state.withLock { $0.saveResults = newValue } }
    }
    var detailCount: Int { state.withLock { $0.detailCount } }
    var savedBodies: [GeneralDraftSaveBody] { state.withLock { $0.savedBodies } }

    func generalDraft(id: String) async throws(CancellationError) -> DomainResult<GeneralDraftDetail> {
        state.withLock { state in
            state.detailCount += 1
            return state.detail
        }
    }

    func saveGeneralDraft(id: String, body: GeneralDraftSaveBody) async throws(CancellationError) -> DomainResult<Int64>
    {
        state.withLock { $0.savedBodies.append(body) }
        await gate.pass()
        return state.withLock { state in
            state.saveResults.isEmpty ? .success(Int64(state.savedBodies.count) + 10) : state.saveResults.removeFirst()
        }
    }
}

final class FakeGeneralStories: GeneralStoryRequests {
    private struct State {
        var presignResult: DomainResult<ImagePresign> = .success(
            ImagePresign(uploadUrl: "https://upload.example.com/put", objectKey: "uploaded")
        )
        var registerResult: DomainResult<String> = .success("s1")
        var uploads = 0
        var registered: [GeneralStoryRequest] = []
    }

    private let state = Mutex(State())
    /// 등록 응답을 붙잡아 둡니다.
    let gate = FakeGate()
    var presignResult: DomainResult<ImagePresign> {
        get { state.withLock { $0.presignResult } }
        set { state.withLock { $0.presignResult = newValue } }
    }
    var registerResult: DomainResult<String> {
        get { state.withLock { $0.registerResult } }
        set { state.withLock { $0.registerResult = newValue } }
    }
    var uploads: Int { state.withLock { $0.uploads } }
    var registered: [GeneralStoryRequest] { state.withLock { $0.registered } }

    func presign(
        kind: GeneralImageKind,
        contentLength: Int
    ) async throws(CancellationError) -> DomainResult<ImagePresign> {
        presignResult
    }

    func upload(_ data: Data, to url: URL) async throws(CancellationError) -> DomainResult<Void> {
        state.withLock { $0.uploads += 1 }
        return .success(())
    }

    func register(_ request: GeneralStoryRequest) async throws(CancellationError) -> DomainResult<String> {
        state.withLock { $0.registered.append(request) }
        await gate.pass()
        return registerResult
    }
}

/// 붙잡은 동안 지나가려는 호출을 세워 두는 문입니다.
final class FakeGate: Sendable {
    private struct State {
        var isHeld = false
        var waiters: [CheckedContinuation<Void, Never>] = []
    }

    private let state = Mutex(State())

    func hold() {
        state.withLock { $0.isHeld = true }
    }

    func release() {
        let waiters = state.withLock { state in
            state.isHeld = false
            defer { state.waiters = [] }
            return state.waiters
        }
        for waiter in waiters { waiter.resume() }
    }

    func pass() async {
        await withCheckedContinuation { continuation in
            let waits = state.withLock { state in
                if state.isHeld { state.waiters.append(continuation) }
                return state.isHeld
            }
            if !waits { continuation.resume() }
        }
    }
}

@MainActor
@Suite("일반 제작 임시 파일")
struct GeneralImageFilesTests {
    @Test("올린 파일은 자리의 파일이 되고 교체, 지우기, 해제 때 지운다")
    func lifecycle() throws {
        var files: GeneralImageFiles? = GeneralImageFiles()
        let first = try #require(files?.write(Data([1])))
        let second = try #require(files?.write(Data([2])))
        let failed = try #require(files?.write(Data([3])))
        let kept = try #require(files?.write(Data([4])))
        files?.adopt(first, for: .cover)
        files?.adopt(second, for: .cover)
        files?.discard(failed)
        #expect(!exists(first))
        #expect(exists(second))
        #expect(!exists(failed))
        files?.adopt(kept, for: .character("c1"))
        files?.release(.character("c1"))
        #expect(!exists(kept))
        let pending = try #require(files?.write(Data([5])))
        files = nil
        #expect(!exists(second))
        #expect(!exists(pending))
    }

    private func exists(_ url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }
}

@MainActor
final class FakeGeneralRecords: GeneralCreationRecords {
    var memberId: String? = "a"
    var acceptedValue: Bool? = false
    var recordResults: [Bool] = []
    private(set) var accepted: [String] = []
    private(set) var recordCalls = 0
    private(set) var acceptedChecks = 0

    func isGeneralDraftAccepted(_ draftId: String) async -> Bool? {
        acceptedChecks += 1
        return acceptedValue
    }

    func recordGeneralAcceptance(draftId: String, submissionId: String, ownerId: String) async -> Bool {
        recordCalls += 1
        let succeeded = recordResults.isEmpty ? true : recordResults.removeFirst()
        if succeeded { accepted.append(draftId) }
        return succeeded
    }
}
