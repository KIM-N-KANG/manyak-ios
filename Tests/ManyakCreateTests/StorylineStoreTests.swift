import Foundation
import ManyakAnalytics
import ManyakTesting
import Synchronization
import Testing

@testable import ManyakCommon
@testable import ManyakCreate

@MainActor
@Suite("스토리라인 단계 Store")
struct StorylineStoreTests {
    private let analytics = CreateAnalyticsLog()
    private let catalog = FakeKeywordCatalog()
    private let sessions = SimpleCreationSessions()
    private let clock = ManualClock()
    private let requests = FakeStorylineRequests()
    private let database: CreationRecordStore
    private let repository: CreationProgressRepository

    init() throws {
        let opened = try CreationDatabase.inMemory()
        database = CreationRecordStore(open: { opened })
        repository = CreationProgressRepository(
            records: database,
            serverDrafts: FakeServerDrafts(),
            currentOwnerId: { "a" }
        )
    }

    private func makeStore(
        resume: SimpleDraftResume? = nil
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

    /// 키워드 단계에서 넘어와 첫 결과를 받은 Store입니다.
    private func generatedStore() async -> (StorylineStore, CreateCollectedEffects<StorylineEffect>) {
        sessions.requestGeneration(Fixture.command, draftId: "d1", tagNames: [1: "로맨스", 101: "다정한"])
        requests.generateResults = [.success(Fixture.generation)]
        let (store, effects) = makeStore()
        store.send(.appeared)
        // 결과를 보인 뒤에도 생성 작업은 결과를 기기에 기록할 때까지 남아 있어 그 사이 다시 만들기는 무시됩니다.
        #expect(await waitUntil { store.state.phase == .loaded && !store.hasRunningTasks })
        return (store, effects)
    }

    private func row() async -> PendingStoryCreationRecord? {
        try? await database.pendingCreation(draftId: "d1", ownerId: "a")
    }

    /// 기기 기록처럼 기다려야 읽히는 조건이 참이 될 때까지 기다립니다.
    private func eventually(_ condition: () async -> Bool) async -> Bool {
        for _ in 0..<500 {
            if await condition() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return false
    }

    @Test("키워드 단계의 요청을 보내기 전에 생성 중으로 기록하고 결과를 받으면 결과로 기록한다")
    func generatesAndRecords() async throws {
        sessions.requestGeneration(Fixture.command, draftId: "d1", tagNames: [:])
        requests.generateResults = [.success(Fixture.generation)]
        requests.onGenerate = { [database] in
            try? await database.pendingCreation(draftId: "d1", ownerId: "a")?.stage
        }
        let (store, _) = makeStore()
        store.send(.appeared)

        #expect(await waitUntil { store.state.phase == .loaded })
        #expect(requests.stagesSeenOnGenerate == [.storylineGeneration])
        #expect(requests.generated.map(\.requestId) == ["r1"])
        #expect(store.state.generation == Fixture.generation)
        #expect(store.state.activeIndex == 0)
        #expect(store.state.canSelect)
        #expect(await waitUntil { sessions.storylines?.generation == Fixture.generation })
        let saved = await row()
        #expect(saved?.stage == .storyDraft)
        #expect(saved?.serverDraftVersion == 0)
        #expect(
            await repository.storylineRecord(draftId: "d1")
                == .result(
                    Fixture.generation,
                    command: Fixture.command,
                    progress: CreationProgress(),
                    serverDraftVersion: 0
                )
        )
        #expect(analytics.names.first == "client_storyCreate_step_viewed")
    }

    @Test("생성 중에는 15초와 30초에 지연 힌트를 하나씩 더한다")
    func delayHints() async {
        sessions.requestGeneration(Fixture.command, draftId: "d1", tagNames: [:])
        requests.holdsGenerate = true
        let (store, _) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { store.state.phase == .generating && clock.pendingSleepCount == 1 })
        clock.advance(by: .seconds(15))
        #expect(await waitUntil { store.state.delayHints == 1 })
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        clock.advance(by: .seconds(15))
        #expect(await waitUntil { store.state.delayHints == 2 })
    }

    @Test("409는 생성 중으로 두고 화면이 보이고 포그라운드인 동안만 3초마다 복구 조회한다")
    func conflictRecovers() async {
        sessions.requestGeneration(Fixture.command, draftId: "d1", tagNames: [:])
        requests.generateResults = [.failure(.server(status: 409, code: "CONFLICT", requestId: nil))]
        requests.statusResults = [.success(.pending), .failure(.network), .success(.storylines(Fixture.generation))]
        let (store, _) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { requests.generated.count == 1 })
        try? await Task.sleep(for: .milliseconds(50))
        #expect(requests.statusCalls.isEmpty)
        #expect(store.state.phase == .generating)

        store.send(.visibilityChanged(isVisible: true, isForeground: true))
        #expect(await waitUntil { requests.statusCalls == ["r1"] })
        // 남는 대기는 지연 힌트 하나입니다.
        store.send(.visibilityChanged(isVisible: true, isForeground: false))
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        store.send(.visibilityChanged(isVisible: true, isForeground: true))
        // 다시 보이면 바로 한 번 조회하고 네트워크 실패는 다음 주기로 넘깁니다.
        #expect(await waitUntil { requests.statusCalls.count == 2 && clock.pendingSleepCount == 2 })
        clock.advance(by: .seconds(3))
        #expect(await waitUntil { store.state.phase == .loaded })
        #expect(store.state.generation == Fixture.generation)
        #expect(await row()?.stage == .storyDraft)
    }

    @Test("네트워크 실패는 생성 중 기록을 남기고 다시 만들기는 같은 요청을 다시 보낸다")
    func networkFailureKeepsRecord() async {
        sessions.requestGeneration(Fixture.command, draftId: "d1", tagNames: [:])
        requests.generateResults = [.failure(.network), .success(Fixture.generation)]
        let (store, _) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { store.state.hasGenerationError })
        #expect(store.state.phase == .loaded)
        #expect(store.state.generation == nil)
        #expect(!store.state.canSelect)
        #expect(await row()?.stage == .storylineGeneration)

        store.send(.regenerate)
        #expect(await waitUntil { store.state.generation == Fixture.generation })
        #expect(requests.generated.map(\.requestId) == ["r1", "r1"])
        #expect(requests.generated.last?.isRegenerated == false)
    }

    @Test("결과 없이 서버가 실패하면 기록을 지운다")
    func serverFailureRemovesRecord() async {
        sessions.requestGeneration(Fixture.command, draftId: "d1", tagNames: [:])
        requests.generateResults = [.failure(.server(status: 502, code: nil, requestId: nil))]
        let (store, _) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { store.state.hasGenerationError })
        #expect(await eventually { await row() == nil })
    }

    @Test("다시 만들기는 새 요청에 부모를 싣고, 실패하면 이전 결과와 탭을 그대로 두고 기록도 되돌린다")
    func regenerateFailureKeepsPrevious() async {
        let (store, _) = await generatedStore()
        store.send(.selectTab(2))
        #expect(await waitUntil { store.state.activeIndex == 2 })
        requests.generateResults = [.failure(.server(status: 500, code: nil, requestId: nil))]
        store.send(.regenerate)
        #expect(await waitUntil { store.state.hasGenerationError })
        let regenerated = requests.generated.last
        #expect(regenerated?.requestId != "r1")
        #expect(regenerated?.parentCreationId == "r1")
        #expect(regenerated?.isRegenerated == true)
        #expect(store.state.generation == Fixture.generation)
        #expect(store.state.activeIndex == 2)
        let restored = StorylineRecord.result(
            Fixture.generation,
            command: Fixture.command,
            progress: CreationProgress(activeStorylineIndex: 2),
            serverDraftVersion: 0
        )
        #expect(await eventually { await repository.storylineRecord(draftId: "d1") == restored })
        #expect(analytics.names.contains("client_storyCreate_regenerateButton_clicked"))
    }

    @Test("내용 거절은 키워드 단계로 돌려보내고 키워드 단계가 거절된 선택을 채운다")
    func rejectionReturnsToKeyword() async {
        sessions.requestGeneration(Fixture.command, draftId: "d1", tagNames: [:])
        requests.generateResults = [.failure(.server(status: 422, code: "CONTENT_REJECTED", requestId: nil))]
        let (store, effects) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { effects.received == [.restartAtKeyword(draftId: "d1", notFound: false)] })
        #expect(await row() == nil)
        // 만들기만 하고 아직 보이지 않은 키워드 단계는 거절된 선택을 꺼내지 않습니다.
        let makeKeyword = {
            KeywordStore(
                draftId: "d1",
                resume: nil,
                catalog: catalog,
                drafts: repository,
                sessions: sessions,
                analytics: analytics,
                clock: clock
            )
        }
        _ = makeKeyword()

        let keyword = makeKeyword()
        keyword.send(.appeared)
        #expect(await waitUntil { keyword.state.contentRejected })
        #expect(keyword.state.genres == [1])
        #expect(keyword.state.protagonist.name == "서린")
        #expect(keyword.state.protagonist.selectedTagIds == [101])
        #expect(keyword.state.protagonist.customTags == [CustomKeyword(name: "기억을 잃은", selected: true)])
        #expect(keyword.state.supporting.map(\.character.selectedTagIds) == [[201]])
        #expect(keyword.state.footerError == .contentRejected)
        #expect(sessions.takeReturningKeywords(draftId: "d1") == nil)
    }

    @Test("기기 기록을 쓰지 못하면 보내지 않고 실패로 보이며 키워드는 볼 수 있다")
    func recordFailureDoesNotSend() async {
        let ownerless = CreationProgressRepository(
            records: database,
            serverDrafts: FakeServerDrafts(),
            currentOwnerId: { nil }
        )
        sessions.requestGeneration(Fixture.command, draftId: "d1", tagNames: [1: "로맨스", 101: "다정한", 201: "수상한"])
        let store = StorylineStore(
            draftId: "d1",
            resume: nil,
            requests: requests,
            records: ownerless,
            catalog: catalog,
            sessions: sessions,
            analytics: analytics,
            clock: clock
        )
        store.send(.appeared)
        #expect(await waitUntil { store.state.hasGenerationError })
        #expect(requests.generated.isEmpty)
        #expect(store.state.hasKeywords)
        store.send(.showKeywords)
        #expect(await waitUntil { if case .loaded = store.state.keywordsSheet { true } else { false } })
    }

    @Test("생성 중에 다시 만들기를 거듭 눌러도 요청은 하나만 보낸다")
    func regenerateWhileGeneratingIsIgnored() async {
        let (store, _) = await generatedStore()
        requests.holdsGenerate = true
        store.send(.regenerate)
        store.send(.regenerate)
        store.send(.regenerate)
        #expect(await waitUntil { requests.generated.count == 2 })
        try? await Task.sleep(for: .milliseconds(50))
        #expect(requests.generated.count == 2)
        #expect(store.state.phase == .generating)
    }

    @Test("다시 만들기가 거절되면 이전 결과로 기록을 되돌리고 다시 만들기의 키워드로 키워드 단계를 연다")
    func regenerateRejection() async {
        let (store, effects) = await generatedStore()
        requests.generateResults = [.failure(.server(status: 422, code: "CONTENT_REJECTED", requestId: nil))]
        store.send(.regenerate)
        #expect(await waitUntil { effects.received == [.restartAtKeyword(draftId: "d1", notFound: false)] })
        #expect(sessions.storylines == nil)
        #expect(sessions.takeReturningKeywords(draftId: "d1")?.snapshot.selectedGenreTagIds == [1])
        let previous = StorylineRecord.result(
            Fixture.generation,
            command: Fixture.command,
            progress: CreationProgress(),
            serverDraftVersion: 0
        )
        #expect(await eventually { await repository.storylineRecord(draftId: "d1") == previous })
    }

    @Test(
        "복구 조회가 404이거나 스토리 완성 결과면 실패로 보이고 기록을 지운다",
        arguments: [
            DomainResult<CreationRequestStatus>.failure(.server(status: 404, code: nil, requestId: nil)),
            .success(.story(id: "s1", title: "제목")),
        ]
    )
    func recoveryUnexpected(_ status: DomainResult<CreationRequestStatus>) async {
        _ = await repository.saveGenerating(draftId: "d1", command: Fixture.command, serverDraftVersion: nil)
        requests.statusResults = [status]
        let (store, _) = makeStore(resume: .device)
        store.send(.appeared)
        store.send(.visibilityChanged(isVisible: true, isForeground: true))
        #expect(await waitUntil { store.state.hasGenerationError })
        #expect(store.state.hasKeywords)
        #expect(await eventually { await row() == nil })
    }

    @Test("생성 중 기록으로 이어 가면 복구 조회하고 FAILED면 실패로 보이고 기록을 지운다")
    func resumeGenerating() async throws {
        _ = await repository.saveGenerating(draftId: "d1", command: Fixture.command, serverDraftVersion: nil)
        requests.statusResults = [.success(.failed)]
        let (store, _) = makeStore(resume: .device)
        store.send(.appeared)
        store.send(.visibilityChanged(isVisible: true, isForeground: true))
        #expect(await waitUntil { store.state.hasGenerationError })
        #expect(requests.statusCalls == ["r1"])
        #expect(requests.generated.isEmpty)
        #expect(await eventually { await row() == nil })
    }

    @Test("결과 기록으로 이어 가면 저장한 탭을 열고 기준 version을 이어 쓴다")
    func resumeResult() async {
        _ = await repository.saveResult(
            StorylineSessionResult(
                generation: Fixture.generation,
                command: Fixture.command,
                progress: CreationProgress(activeStorylineIndex: 1, artStyle: "WEBTOON")
            ),
            draftId: "d1",
            serverDraftVersion: 7
        )
        let (store, _) = makeStore(resume: .device)
        store.send(.appeared)
        #expect(await waitUntil { store.state.phase == .loaded })
        #expect(store.state.activeIndex == 1)
        #expect(sessions.serverDraftVersion == 7)
        #expect(sessions.storylines?.progress.artStyle == "WEBTOON")

        requests.generateResults = [.success(Fixture.generation)]
        store.send(.regenerate)
        #expect(await waitUntil { requests.generated.count == 1 })
        #expect(await waitUntil { store.state.phase == .loaded && !store.state.hasGenerationError })
        // 새 결과는 탭과 선택을 비우되 화풍은 남깁니다.
        #expect(store.state.activeIndex == 0)
        #expect(sessions.storylines?.progress == CreationProgress(artStyle: "WEBTOON"))
        #expect(await eventually { await row()?.serverDraftVersion == 7 })
    }

    @Test("이어 갈 기록이 없으면 같은 초안의 키워드 단계로 다시 시작하고 카드로 열었으면 찾지 못했다고 알린다")
    func restartsWithoutRecord() async {
        let (resumed, resumedEffects) = makeStore(resume: .device)
        resumed.send(.appeared)
        #expect(await waitUntil { resumedEffects.received == [.restartAtKeyword(draftId: "d1", notFound: true)] })
        let (fresh, freshEffects) = makeStore()
        fresh.send(.appeared)
        #expect(await waitUntil { freshEffects.received == [.restartAtKeyword(draftId: "d1", notFound: false)] })
    }

    @Test("탭을 고르고 선택하면 그 순번으로 추가 정보를 열고 세션에 남긴다")
    func selectsStoryline() async {
        let (store, effects) = await generatedStore()
        store.send(.selectTab(5))
        store.send(.selectTab(1))
        #expect(await waitUntil { store.state.activeIndex == 1 })
        store.send(.select)
        #expect(await waitUntil { effects.received == [.openAdditionalInfo(draftId: "d1", storylineIndex: 1)] })
        #expect(sessions.storylines?.progress.selectedStorylineIndex == 1)
        #expect(sessions.storylines?.progress.activeStorylineIndex == 1)
        #expect(analytics.names.contains("client_storyCreate_storylineOption_selected"))
    }

    @Test("평가는 마지막 누름 300ms 뒤 한 번만 보내고 같은 평가를 다시 누르면 지운다")
    func ratingDebounce() async {
        let (store, _) = await generatedStore()
        store.send(.toggleRating(.good))
        store.send(.toggleRating(.bad))
        #expect(await waitUntil { store.state.ratings[1] == .bad && clock.pendingSleepCount == 1 })
        clock.advance(by: .milliseconds(300))
        #expect(await waitUntil { requests.rates.count == 1 })
        #expect(requests.rates.first?.rating == .bad)

        store.send(.toggleRating(.bad))
        #expect(await waitUntil { store.state.ratings[1] == nil && clock.pendingSleepCount == 1 })
        clock.advance(by: .milliseconds(300))
        #expect(await waitUntil { requests.rates.count == 2 })
        #expect(requests.rates.last?.rating == nil)
    }

    @Test("평가를 저장하지 못하면 마지막으로 저장한 값으로 되돌리고 알린다")
    func ratingFailureRestores() async {
        let (store, effects) = await generatedStore()
        requests.ratingFails = true
        store.send(.toggleRating(.good))
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        clock.advance(by: .milliseconds(300))
        #expect(await waitUntil { effects.received == [.ratingSyncFailed] })
        #expect(await waitUntil { store.state.ratings[1] == nil })
    }

    @Test("선택한 키워드는 이름을 아는 것만 묶고 모르는 이름이 있으면 키워드 목록을 다시 받는다")
    func selectedKeywords() async {
        let (store, _) = await generatedStore()
        store.send(.showKeywords)
        #expect(await waitUntil { if case .loaded = store.state.keywordsSheet { true } else { false } })
        guard case .loaded(let groups) = store.state.keywordsSheet else { return }
        #expect(groups.map(\.kind) == [.genre, .protagonist, .supporting(number: nil)])
        #expect(groups.map(\.names) == [["로맨스"], ["다정한", "기억을 잃은"], ["수상한"]])
        #expect(analytics.names.contains("client_storyCreate_selectedTagsButton_clicked"))

        store.send(.dismissKeywords)
        #expect(await waitUntil { store.state.keywordsSheet == nil })
    }

    @Test("선택한 키워드 이름을 받지 못하면 실패를 보이고 다시 시도할 수 있다")
    func selectedKeywordsRetry() async {
        let (store, _) = await generatedStore()
        sessions.leave(draftId: "d1")
        sessions.open(draftId: "d1")
        catalog.failsTags = true
        store.send(.showKeywords)
        #expect(await waitUntil { store.state.keywordsSheet == .failed })
        catalog.failsTags = false
        store.send(.retryKeywords)
        #expect(await waitUntil { if case .loaded = store.state.keywordsSheet { true } else { false } })
    }

    @Test("주변 인물이 둘 이상이면 순번을 붙이고 특징이 없는 인물은 뺀다")
    func keywordGroupNumbers() {
        var command = Fixture.command
        command.supportingCharacters = [
            .init(name: nil, gender: nil, featureTagIds: [], customTags: []),
            .init(name: "도윤", gender: .male, featureTagIds: [201], customTags: ["비밀"]),
        ]
        let groups = StorylineStore.keywordGroups(command, names: [1: "로맨스", 101: "다정한", 201: "수상한"])
        #expect(groups.last == .init(kind: .supporting(number: 2), names: ["수상한", "비밀"]))
        #expect(groups.count == 3)
    }

    @Test("닫으면 세션을 비우고 이탈을 기록한다")
    func closes() async {
        let (store, effects) = await generatedStore()
        store.send(.close)
        #expect(await waitUntil { effects.received == [.close] })
        #expect(sessions.draftId == nil)
        #expect(analytics.names.contains("client_storyCreate_exitButton_clicked"))
    }
}

@Suite("스토리라인 요청과 응답")
struct StorylineDTOTests {
    @Test("생성 본문은 비운 이름, 성별과 첫 생성의 부모를 빼고 배열과 재생성 여부는 보낸다")
    func encodesRequest() throws {
        let data = try JSONEncoder().encode(GenerationRequestDTO(Fixture.command))
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(json["parentCreationId"] == nil)
        #expect(json["isRegenerated"] as? Bool == false)
        #expect(json["customGenreTags"] as? [String] == [])
        let supporting = try #require(json["supportingCharacters"] as? [[String: Any]])
        #expect(supporting.first?["name"] == nil)
        #expect(supporting.first?["gender"] == nil)
        #expect(supporting.first?["customTags"] as? [String] == [])
        let protagonist = try #require(json["protagonist"] as? [String: Any])
        #expect(protagonist["gender"] as? String == "FEMALE")

        let regenerated = try JSONEncoder().encode(GenerationRequestDTO(Fixture.command.regenerated(requestId: "r2")))
        let next = try #require(try JSONSerialization.jsonObject(with: regenerated) as? [String: Any])
        #expect(next["parentCreationId"] as? String == "r1")
        #expect(next["isRegenerated"] as? Bool == true)
    }

    @Test("복구 조회는 단계와 상태로 결과를 가르고 결과 없는 완료와 모르는 값은 해석 실패다")
    func decodesStatus() throws {
        func status(_ json: String) throws -> CreationRequestStatus? {
            try JSONDecoder().decode(CreationStatusDTO.self, from: Data(json.utf8)).status
        }
        #expect(try status(#"{"stage":"STORYLINE_GENERATION","status":"PENDING","result":null}"#) == .pending)
        #expect(try status(#"{"stage":"STORYLINE_GENERATION","status":"FAILED"}"#) == .failed)
        #expect(
            try status(
                #"{"stage":"STORYLINE_GENERATION","status":"COMPLETED","result":{"simpleCreationId":3,"selectedTags":{},"storylines":[{"id":9,"storyline":"s","recommendedInfos":[{"id":1,"text":"t"}]}]}}"#
            )
                == .storylines(
                    StorylineGeneration(
                        simpleCreationId: 3,
                        storylines: [.init(id: 9, storyline: "s", recommendedInfos: [.init(id: 1, text: "t")])]
                    )
                )
        )
        #expect(
            try status(#"{"stage":"STORY_COMPLETION","status":"COMPLETED","result":{"id":"st","title":null}}"#)
                == .story(id: "st", title: "")
        )
        #expect(try status(#"{"stage":"STORYLINE_GENERATION","status":"COMPLETED","result":null}"#) == nil)
        #expect(try status(#"{"stage":"OTHER","status":"COMPLETED","result":{}}"#) == nil)
    }

    @Test("기기 기록의 요청과 진행은 빠진 키를 기본값으로 읽는다")
    func decodesRecordDefaults() throws {
        let command = try JSONDecoder().decode(
            StorylineGenerationCommand.self,
            from: Data(#"{"requestId":"r","protagonist":{}}"#.utf8)
        )
        #expect(command.genreTagIds.isEmpty)
        #expect(command.supportingCharacters.isEmpty)
        #expect(!command.isRegenerated)
        let progress = try JSONDecoder().decode(CreationProgress.self, from: Data(#"{"visibility":"PRIVATE"}"#.utf8))
        #expect(progress == CreationProgress(visibility: "PRIVATE"))
    }
}

private enum Fixture {
    static let command = StorylineGenerationCommand(
        requestId: "r1",
        genreTagIds: [1],
        protagonist: .init(name: "서린", gender: .female, featureTagIds: [101], customTags: ["기억을 잃은"]),
        supportingCharacters: [.init(name: nil, gender: nil, featureTagIds: [201], customTags: [])]
    )
    static let generation = StorylineGeneration(
        simpleCreationId: 42,
        storylines: [
            .init(id: 1, storyline: "첫 번째 **이야기**"),
            .init(id: 2, storyline: "두 번째 *이야기*"),
            .init(id: 3, storyline: "세 번째 이야기"),
        ]
    )
}

final class FakeStorylineRequests: StorylineRequests, Sendable {
    struct Rate: Sendable {
        let storylineId: Int64
        let rating: StorylineRating?
    }

    private struct State {
        var generateResults: [DomainResult<StorylineGeneration>] = []
        var statusResults: [DomainResult<CreationRequestStatus>] = []
        var holdsGenerate = false
        var ratingFails = false
        var generated: [StorylineGenerationCommand] = []
        var statusCalls: [String] = []
        var rates: [Rate] = []
        var stagesSeenOnGenerate: [PendingCreationStage?] = []
        var onGenerate: (@Sendable () async -> PendingCreationStage?)?
    }

    private let state = Mutex(State())

    var generateResults: [DomainResult<StorylineGeneration>] {
        get { state.withLock { $0.generateResults } }
        set { state.withLock { $0.generateResults = newValue } }
    }
    var statusResults: [DomainResult<CreationRequestStatus>] {
        get { state.withLock { $0.statusResults } }
        set { state.withLock { $0.statusResults = newValue } }
    }
    var holdsGenerate: Bool {
        get { state.withLock { $0.holdsGenerate } }
        set { state.withLock { $0.holdsGenerate = newValue } }
    }
    var ratingFails: Bool {
        get { state.withLock { $0.ratingFails } }
        set { state.withLock { $0.ratingFails = newValue } }
    }
    /// 생성 요청을 받는 순간 기기 기록의 단계를 읽어 둡니다.
    var onGenerate: (@Sendable () async -> PendingCreationStage?)? {
        get { state.withLock { $0.onGenerate } }
        set { state.withLock { $0.onGenerate = newValue } }
    }
    var generated: [StorylineGenerationCommand] { state.withLock { $0.generated } }
    var statusCalls: [String] { state.withLock { $0.statusCalls } }
    var rates: [Rate] { state.withLock { $0.rates } }
    var stagesSeenOnGenerate: [PendingCreationStage?] { state.withLock { $0.stagesSeenOnGenerate } }

    func generate(
        _ command: StorylineGenerationCommand
    ) async throws(CancellationError) -> DomainResult<StorylineGeneration> {
        let hook = state.withLock { $0.onGenerate }
        if let hook {
            let stage = await hook()
            state.withLock { $0.stagesSeenOnGenerate.append(stage) }
        }
        let (holds, result) = state.withLock { state in
            state.generated.append(command)
            return (state.holdsGenerate, state.generateResults.isEmpty ? nil : state.generateResults.removeFirst())
        }
        if holds {
            do { try await Task.sleep(for: .seconds(600)) } catch { throw CancellationError() }
        }
        return result ?? .failure(.network)
    }

    func creationStatus(requestId: String) async throws(CancellationError) -> DomainResult<CreationRequestStatus> {
        state.withLock { state in
            state.statusCalls.append(requestId)
            return state.statusResults.isEmpty ? .success(.pending) : state.statusResults.removeFirst()
        }
    }

    func rate(storylineId: Int64, rating: StorylineRating?) async throws(CancellationError) -> DomainResult<Void> {
        state.withLock { state in
            state.rates.append(Rate(storylineId: storylineId, rating: rating))
            return state.ratingFails ? .failure(.server(status: 500, code: nil, requestId: nil)) : .success(())
        }
    }
}
