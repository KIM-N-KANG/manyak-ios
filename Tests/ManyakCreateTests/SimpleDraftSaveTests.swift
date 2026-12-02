import Foundation
import ManyakAnalytics
import ManyakTesting
import Testing

@testable import ManyakCommon
@testable import ManyakCreate
@testable import ManyakNetwork

@MainActor
@Suite("간편 제작 초안 열기와 저장")
struct SimpleDraftStorageTests {
    private let server = FakeServerDrafts()
    private let database: CreationRecordStore
    private let repository: CreationProgressRepository

    init() throws {
        let opened = try CreationDatabase.inMemory()
        database = CreationRecordStore(open: { opened })
        repository = CreationProgressRepository(records: database, serverDrafts: server, currentOwnerId: { "a" })
    }

    private func rows() async -> [PendingStoryCreationRecord] {
        (try? await database.pendingCreations(ownerId: "a")) ?? []
    }

    @Test("서버 카드로 열면 같은 ID의 기기 기록을 새 ID의 기기 초안으로 떼어 두고 서버 초안을 읽는다")
    func serverCardDetachesDeviceRecord() async {
        _ = await repository.saveResult(
            StorylineSessionResult(
                generation: DraftFixture.generation,
                command: DraftFixture.command,
                progress: CreationProgress()
            ),
            draftId: "d1",
            serverDraftVersion: 2
        )
        server.details["d1"] = ServerDraftDetail(version: 5, content: .keyword(DraftFixture.keywords))

        let opening = await repository.openDraft(draftId: "d1", from: .server)

        #expect(opening == .keyword(DraftFixture.keywords, serverDraftVersion: 5))
        let left = await rows()
        #expect(left.count == 1)
        #expect(left.first?.draftId != "d1")
        #expect(left.first?.serverDraftVersion == nil)
        #expect(left.first?.stage == .storyDraft)
    }

    @Test("기기 카드는 기기 기록을 먼저 쓰고 없으면 서버 초안을 읽는다")
    func deviceCardPrefersDeviceRecord() async {
        _ = await repository.saveGenerating(draftId: "d1", command: DraftFixture.command, serverDraftVersion: 3)
        server.details["d1"] = ServerDraftDetail(version: 9, content: .keyword(DraftFixture.keywords))
        #expect(
            await repository.openDraft(draftId: "d1", from: .device)
                == .storyline(.generating(DraftFixture.command, serverDraftVersion: 3))
        )
        server.details["d2"] = ServerDraftDetail(version: 4, content: .keyword(DraftFixture.keywords))
        #expect(
            await repository.openDraft(draftId: "d2", from: .device)
                == .keyword(DraftFixture.keywords, serverDraftVersion: 4)
        )
    }

    @Test("추가 정보 단계 서버 초안은 고른 스토리라인 ID를 순번으로 되돌려 연다")
    func serverStoryDraftRestoresSelection() async {
        var progress = CreationProgress(
            selectedStorylineIndex: 2,
            activeStorylineIndex: 2,
            additionalInfoInputs: ["비 오는 날"],
            artStyle: "WEBTOON",
            visibility: "PRIVATE"
        )
        let payload = StoryDraftPayload(
            generation: DraftFixture.generation,
            command: DraftFixture.command,
            progress: progress
        )
        #expect(payload.step == .additionalInfo)
        #expect(payload.selectedStorylineId == 3)
        server.details["d1"] = ServerDraftDetail(
            version: 6,
            content: .story(payload, generation: DraftFixture.generation)
        )

        let opening = await repository.openDraft(draftId: "d1", from: .server)

        progress.selectedRecommendations = []
        #expect(
            opening
                == .storyline(
                    .result(
                        DraftFixture.generation,
                        command: DraftFixture.command,
                        progress: progress,
                        serverDraftVersion: 6
                    )
                )
        )
    }

    @Test("결과를 잃은 초안과 없는 초안은 찾지 못함, 읽지 못한 초안과 네트워크 실패는 불러오기 실패다")
    func openFailures() async {
        let payload = StoryDraftPayload(
            generation: DraftFixture.generation,
            command: DraftFixture.command,
            progress: CreationProgress()
        )
        server.details["lost"] = ServerDraftDetail(version: 3, content: .story(payload, generation: nil))
        server.details["other"] = ServerDraftDetail(version: 1, content: .unreadable)
        #expect(await repository.openDraft(draftId: "lost", from: .server) == .notFound(serverDraftVersion: 3))
        #expect(await repository.openDraft(draftId: "none", from: .server) == .notFound(serverDraftVersion: nil))
        #expect(await repository.openDraft(draftId: "other", from: .server) == .failed)
        server.detailFails = true
        #expect(await repository.openDraft(draftId: "lost", from: .device) == .failed)
    }

    @Test("서버 세션 키워드는 서버에만 쓰고, 기준 version을 싣고, 입력을 모두 지우면 서버 초안을 지운다")
    func savesKeywordsOnServer() async {
        #expect(
            await repository.saveKeywords(DraftFixture.keywords, draftId: "d1", serverDraftVersion: 0)
                == .saved(serverDraftVersion: 1)
        )
        #expect(
            await repository.saveKeywords(DraftFixture.keywords, draftId: "d1", serverDraftVersion: 1)
                == .saved(serverDraftVersion: 2)
        )
        #expect(server.saved.map(\.body.baseVersion) == [nil, 1])
        #expect(server.saved.map(\.body.stage) == ["KEYWORD_DRAFT", "KEYWORD_DRAFT"])
        #expect(await rows().isEmpty)

        var empty = KeywordDraftSnapshot()
        empty.supportingCharacters = [KeywordCharacter()]
        #expect(
            await repository.saveKeywords(empty, draftId: "d1", serverDraftVersion: 2)
                == .saved(serverDraftVersion: 0)
        )
        #expect(server.deleted == ["d1"])
        // 서버에 아직 없으면 지울 것도 보낼 것도 없습니다.
        #expect(
            await repository.saveKeywords(empty, draftId: "d2", serverDraftVersion: 0)
                == .saved(serverDraftVersion: 0)
        )
        #expect(server.saved.count == 2)
    }

    @Test("기기 세션 키워드는 기기 기록에만 쓰고 생성 기록은 키워드로 덮지 않는다")
    func savesKeywordsOnDevice() async {
        #expect(
            await repository.saveKeywords(DraftFixture.keywords, draftId: "d1", serverDraftVersion: nil)
                == .saved(serverDraftVersion: nil)
        )
        #expect(await rows().first?.stage == .keywordDraft)
        #expect(server.saved.isEmpty)
        #expect(
            await repository.openDraft(draftId: "d1", from: .device)
                == .keyword(DraftFixture.keywords, serverDraftVersion: nil)
        )

        _ = await repository.saveGenerating(draftId: "d2", command: DraftFixture.command, serverDraftVersion: nil)
        #expect(
            await repository.saveKeywords(DraftFixture.keywords, draftId: "d2", serverDraftVersion: nil)
                == .failed(.general)
        )
    }

    @Test("서버 세션 결과를 저장하면 STORY_DRAFT로 쓰고 그 초안의 기기 기록을 지운다")
    func savesStorylinesOnServer() async {
        let progress = CreationProgress(selectedStorylineIndex: 1, additionalInfoInputs: ["입력"])
        _ = await repository.saveResult(
            StorylineSessionResult(
                generation: DraftFixture.generation,
                command: DraftFixture.command,
                progress: progress
            ),
            draftId: "d1",
            serverDraftVersion: 0
        )
        let result = StorylineSessionResult(
            generation: DraftFixture.generation,
            command: DraftFixture.command,
            progress: progress
        )

        #expect(
            await repository.saveStorylines(result, draftId: "d1", serverDraftVersion: 0)
                == .saved(serverDraftVersion: 1)
        )
        let body = server.saved.first?.body
        #expect(body?.stage == "STORY_DRAFT")
        #expect(body?.baseVersion == nil)
        #expect(body?.generationRequestId == "r1")
        #expect(body?.oneLineIntro == "두 번째 이야기")
        #expect(await rows().isEmpty)
    }

    @Test("충돌은 상세로 지금 version을 받고, 상한과 용량 초과는 따로 알린다")
    func saveFailures() async {
        server.details["d1"] = ServerDraftDetail(version: 7, content: .keyword(DraftFixture.keywords))
        server.saveResults = [
            .failure(.server(status: 409, code: "DRAFT_VERSION_CONFLICT", requestId: nil)),
            .failure(.server(status: 400, code: "DRAFT_LIMIT_EXCEEDED", requestId: nil)),
            .failure(.server(status: 400, code: "DRAFT_PAYLOAD_TOO_LARGE", requestId: nil)),
            .failure(.network),
        ]
        let save = { await repository.saveKeywords(DraftFixture.keywords, draftId: "d1", serverDraftVersion: 5) }
        #expect(await save() == .conflict(version: 7))
        #expect(await save() == .failed(.limitExceeded))
        #expect(await save() == .failed(.tooLarge))
        #expect(await save() == .failed(.general))
    }

    @Test("기준 version이 있는 저장이 거절됐는데 초안이 사라졌으면 같은 ID와 입력을 새 초안으로 쓴다")
    func resavesDeletedDraft() async {
        server.saveResults = [.failure(.server(status: 400, code: "BAD_REQUEST", requestId: nil)), .success(1)]
        #expect(
            await repository.saveKeywords(DraftFixture.keywords, draftId: "d1", serverDraftVersion: 4)
                == .saved(serverDraftVersion: 1)
        )
        #expect(server.saved.map(\.body.baseVersion) == [4, nil])
        #expect(server.saved.map(\.id) == ["d1", "d1"])
    }
}

@Suite("서버 초안 요청과 응답")
struct StoryDraftDTOTests {
    @Test("저장 본문은 기준 version이 없으면 키를 빼고 STORY_DRAFT payload는 없는 값을 null로 쓴다")
    func encodesSaveBody() throws {
        let payload = StoryDraftPayload(
            generation: DraftFixture.generation,
            command: DraftFixture.command,
            progress: CreationProgress(activeStorylineIndex: 1)
        )
        let body = SimpleDraftSaveBody.story(payload, generation: DraftFixture.generation, baseVersion: nil)
        let json = try #require(
            JSONSerialization.jsonObject(with: ServerJSON.makeEncoder().encode(body)) as? [String: Any]
        )
        #expect(json["mode"] as? String == "SIMPLE")
        #expect(json["stage"] as? String == "STORY_DRAFT")
        #expect(json["schemaVersion"] as? Int == 1)
        #expect(json["baseVersion"] == nil)
        #expect(json["generationRequestId"] as? String == "r1")
        let inner = try #require(json["payload"] as? [String: Any])
        #expect(inner["step"] as? String == "storyline-select")
        #expect(inner["activeStorylineIndex"] as? Int == 1)
        #expect(inner["selectedStorylineId"] is NSNull)
        #expect(inner["visibility"] as? String == "PUBLIC")
        #expect(inner["completionRequest"] is NSNull)
        let request = try #require(inner["generationRequest"] as? [String: Any])
        #expect(request["requestId"] as? String == "r1")
        #expect(request["genreTagIds"] as? [Int] == [1])
    }

    @Test("상세는 간편 제작 v1만 열고 완료된 생성 결과를 싣는다")
    func decodesDetail() throws {
        let story = """
            {"draftId":"d1","mode":"SIMPLE","stage":"STORY_DRAFT","version":3,"schemaVersion":1,
             "payload":{"step":"additional-info","generationRequest":{"requestId":"r1","genreTagIds":[1],
               "protagonist":{"name":"서린","featureTagIds":[101]}},"selectedStorylineId":2,
               "additionalInfos":["a"],"visibility":"PRIVATE","futureField":1},
             "generation":{"stage":"STORYLINE_GENERATION","status":"COMPLETED",
               "result":{"simpleCreationId":42,"storylines":[{"id":1,"storyline":"x"},{"id":2,"storyline":"y"}]}}}
            """
        let detail = try ServerJSON.makeDecoder().decode(DraftDetailDTO.self, from: Data(story.utf8)).detail
        guard case .story(let payload, let generation?) = detail.content else {
            Issue.record("STORY_DRAFT를 열지 못했습니다.")
            return
        }
        #expect(detail.version == 3)
        #expect(payload.progress(in: generation).selectedStorylineIndex == 1)
        #expect(payload.progress(in: generation).visibility == "PRIVATE")

        let pending = story.replacingOccurrences(of: "\"COMPLETED\"", with: "\"PENDING\"")
        let lost = try ServerJSON.makeDecoder().decode(DraftDetailDTO.self, from: Data(pending.utf8)).detail
        #expect(lost.content == .story(payload, generation: nil))

        let future = story.replacingOccurrences(of: "\"schemaVersion\":1", with: "\"schemaVersion\":2")
        #expect(
            try ServerJSON.makeDecoder().decode(DraftDetailDTO.self, from: Data(future.utf8)).detail.content
                == .unreadable
        )

        let keyword = """
            {"mode":"SIMPLE","stage":"KEYWORD_DRAFT","version":1,"schemaVersion":1,
             "payload":{"selectedGenreTagIds":[1],"protagonist":{"name":"서린","gender":"FEMALE"}}}
            """
        let opened = try ServerJSON.makeDecoder().decode(DraftDetailDTO.self, from: Data(keyword.utf8)).detail
        guard case .keyword(let snapshot) = opened.content else {
            Issue.record("KEYWORD_DRAFT를 열지 못했습니다.")
            return
        }
        #expect(snapshot.selectedGenreTagIds == [1])
        #expect(snapshot.protagonist.gender == .female)
    }
}

@MainActor
@Suite("임시 저장 버튼과 카드 재개")
struct SimpleDraftSaveStoreTests {
    private let analytics = CreateAnalyticsLog()
    private let catalog = FakeKeywordCatalog()
    private let sessions = SimpleCreationSessions()
    private let clock = ManualClock()
    private let server = FakeServerDrafts()
    private let requests = FakeStorylineRequests()
    private let database: CreationRecordStore
    private let repository: CreationProgressRepository

    init() throws {
        let opened = try CreationDatabase.inMemory()
        database = CreationRecordStore(open: { opened })
        repository = CreationProgressRepository(records: database, serverDrafts: server, currentOwnerId: { "a" })
    }

    private func storylineStore(
        resume: SimpleDraftResume?
    ) -> (StorylineStore, CreateCollectedEffects<StorylineEffect>) {
        let store = StorylineStore(
            draftId: "d1",
            resume: resume,
            requests: requests,
            records: repository,
            catalog: catalog,
            sessions: sessions,
            analytics: analytics,
            clock: clock
        )
        return (store, CreateCollectedEffects(store.effects()))
    }

    private func keywordStore(resume: SimpleDraftResume?) -> (KeywordStore, CreateCollectedEffects<KeywordEffect>) {
        let store = KeywordStore(
            draftId: "d1",
            resume: resume,
            catalog: catalog,
            drafts: repository,
            sessions: sessions,
            analytics: analytics,
            clock: clock
        )
        return (store, CreateCollectedEffects(store.effects()))
    }

    /// 서버 세션의 결과 기록으로 연 스토리라인 단계입니다.
    private func resumedStoryline() async -> (StorylineStore, CreateCollectedEffects<StorylineEffect>) {
        _ = await repository.saveResult(
            StorylineSessionResult(
                generation: DraftFixture.generation,
                command: DraftFixture.command,
                progress: CreationProgress()
            ),
            draftId: "d1",
            serverDraftVersion: 0
        )
        let (store, effects) = storylineStore(resume: .device)
        store.send(.appeared)
        _ = await waitUntil { store.state.phase == .loaded }
        return (store, effects)
    }

    @Test("결과를 연 직후에는 저장할 것이 없고 탭을 바꾸면 저장할 수 있다")
    func savesOnlyChanges() async {
        let (store, _) = await resumedStoryline()
        #expect(!store.canSaveDraft)
        store.send(.enteredBackground)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(server.saved.isEmpty)
        store.send(.selectTab(1))
        #expect(await waitUntil { store.canSaveDraft })
    }

    @Test("저장 버튼은 요청 중과 성공 뒤 2초 동안 잠기고 성공을 알리며 기기 기록을 서버 초안으로 옮긴다")
    func saveButtonLocks() async throws {
        let (store, effects) = await resumedStoryline()
        store.send(.selectTab(2))
        store.send(.saveDraft)
        #expect(await waitUntil { effects.received == [.draftNotice(.saved)] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.draftSave.status == .saved)
        #expect(server.saved.count == 1)
        #expect(sessions.serverDraftVersion == 1)
        #expect(try await database.pendingCreations(ownerId: "a").isEmpty)
        #expect(analytics.names.filter { $0 == "client_storyCreate_draftSaved" }.count == 1)

        store.send(.selectTab(0))
        #expect(await waitUntil { sessions.hasUnsavedStorylines(draftId: "d1") })
        #expect(!store.canSaveDraft)
        #expect(await waitUntil { clock.pendingSleepCount > 0 })
        clock.advance(by: .seconds(2))
        #expect(await waitUntil { store.state.draftSave.status == .idle })
        #expect(store.canSaveDraft)
    }

    @Test("다시 만들기는 진행 중인 임시 저장이 끝난 뒤 그 version으로 생성 중을 기록해 저장이 기록을 지우지 않는다")
    func generationWaitsForSave() async throws {
        let (store, _) = await resumedStoryline()
        server.saveDelay = .milliseconds(100)
        requests.holdsGenerate = true
        store.send(.selectTab(1))
        store.send(.saveDraft)
        #expect(await waitUntil { server.saved.count == 1 })
        store.send(.regenerate)
        #expect(await waitUntil(timeout: .seconds(2)) { !requests.generated.isEmpty })
        let row = try await database.pendingCreation(draftId: "d1", ownerId: "a")
        #expect(row?.stage == .storylineGeneration)
        #expect(row?.serverDraftVersion == 1)
    }

    @Test("충돌이면 확인을 기다리고 덮어쓰기는 서버의 지금 version으로 저장한다")
    func resolvesConflict() async {
        let (store, effects) = await resumedStoryline()
        server.details["d1"] = ServerDraftDetail(version: 8, content: .keyword(DraftFixture.keywords))
        server.saveResults = [.failure(.server(status: 409, code: "DRAFT_VERSION_CONFLICT", requestId: nil))]
        store.send(.selectTab(1))
        store.send(.saveDraft)
        #expect(await waitUntil { store.state.draftSave.conflictVersion == 8 })
        #expect(effects.received.isEmpty)

        store.send(.resolveDraftConflict(overwrite: true))
        #expect(await waitUntil { effects.received == [.draftNotice(.saved)] })
        #expect(server.saved.map(\.body.baseVersion) == [nil, 8])
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.draftSave.conflictVersion == nil)
    }

    @Test("백그라운드 저장은 실패를 알리지 않고 버튼을 잠그지 않는다")
    func backgroundSaveIsSilent() async {
        let (store, effects) = await resumedStoryline()
        server.saveResults = [.failure(.network)]
        store.send(.selectTab(1))
        store.send(.enteredBackground)
        #expect(await waitUntil { server.saved.count == 1 })
        try? await Task.sleep(for: .milliseconds(50))
        #expect(effects.received.isEmpty)
        #expect(store.state.draftSave == DraftSaveState())
        #expect(store.canSaveDraft)
    }

    @Test("서버 카드의 추가 정보 초안은 결과를 보인 뒤 추가 정보 단계로 넘어간다")
    func serverCardOpensAdditionalInfo() async {
        let progress = CreationProgress(selectedStorylineIndex: 1, activeStorylineIndex: 1)
        server.details["d1"] = ServerDraftDetail(
            version: 4,
            content: .story(
                StoryDraftPayload(
                    generation: DraftFixture.generation,
                    command: DraftFixture.command,
                    progress: progress
                ),
                generation: DraftFixture.generation
            )
        )
        let (store, effects) = storylineStore(resume: .server)
        store.send(.appeared)
        #expect(await waitUntil { effects.received == [.openAdditionalInfo(draftId: "d1", storylineIndex: 1)] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.activeIndex == 1)
        #expect(sessions.serverDraftVersion == 4)
        #expect(!store.canSaveDraft)
    }

    @Test("서버 초안을 읽지 못하면 다시 시도를 두고, 다시 시도해 결과를 연다")
    func retriesLoad() async {
        server.detailFails = true
        let (store, _) = storylineStore(resume: .server)
        store.send(.appeared)
        #expect(await waitUntil { store.state.phase == .loadFailed })
        server.detailFails = false
        server.details["d1"] = ServerDraftDetail(
            version: 2,
            content: .story(
                StoryDraftPayload(
                    generation: DraftFixture.generation,
                    command: DraftFixture.command,
                    progress: CreationProgress()
                ),
                generation: DraftFixture.generation
            )
        )
        store.send(.retryLoad)
        #expect(await waitUntil { store.state.phase == .loaded })
    }

    @Test("키워드 서버 카드는 입력을 채우고, 바꾼 입력을 앞 저장의 version 위에 이어 쓴다")
    func keywordCardResumesAndSaves() async {
        server.details["d1"] = ServerDraftDetail(version: 3, content: .keyword(DraftFixture.keywords))
        server.saveResults = [.success(4), .success(5)]
        let (store, effects) = keywordStore(resume: .server)
        store.send(.appeared)
        #expect(await waitUntil { store.state.draftLoad == .ready && store.state.protagonist.name == "서린" })
        #expect(store.state.genres == [1])
        #expect(!store.state.canSaveDraft)

        store.send(.changeName(.protagonist, "도윤"))
        #expect(await waitUntil { store.state.canSaveDraft })
        store.send(.enteredBackground)
        store.send(.saveDraft)
        #expect(await waitUntil { effects.received == [.draftNotice(.saved)] })
        #expect(server.saved.map(\.body.baseVersion) == [3, 4])
        #expect(sessions.serverDraftVersion == 5)
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(!store.state.hasUnsavedChanges)
        #expect(analytics.names.filter { $0 == "client_storyCreate_draftSaved" }.count == 2)
    }

    @Test("카드로 연 키워드 초안이 없으면 알리고 빈 입력으로 시작한다")
    func keywordCardNotFound() async {
        let (store, effects) = keywordStore(resume: .server)
        store.send(.appeared)
        #expect(await waitUntil { effects.received == [.draftNotFound] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.draftLoad == .ready)
        #expect(sessions.serverDraftVersion == 0)
    }

    @Test("새 키워드 단계는 처음 빈 주변 인물만으로 저장할 입력이 있다고 보지 않는다")
    func newKeywordHasNothingToSave() async {
        let (store, _) = keywordStore(resume: nil)
        store.send(.appeared)
        store.send(.enteredBackground)
        #expect(!store.state.canSaveDraft)
        try? await Task.sleep(for: .milliseconds(50))
        #expect(server.saved.isEmpty)
    }
}

private enum DraftFixture {
    static let command = StorylineGenerationCommand(
        requestId: "r1",
        genreTagIds: [1],
        protagonist: .init(name: "서린", gender: .female, featureTagIds: [101], customTags: []),
        supportingCharacters: []
    )
    static let generation = StorylineGeneration(
        simpleCreationId: 42,
        storylines: [
            .init(id: 1, storyline: "첫 번째 이야기"),
            .init(id: 2, storyline: "두 번째 이야기"),
            .init(id: 3, storyline: "세 번째 이야기"),
        ]
    )
    static var keywords: KeywordDraftSnapshot {
        var snapshot = KeywordDraftSnapshot()
        snapshot.selectedGenreTagIds = [1]
        snapshot.protagonist = KeywordCharacter(name: "서린", gender: .female, selectedTagIds: [101])
        snapshot.supportingCharacters = [KeywordCharacter()]
        return snapshot
    }
}
