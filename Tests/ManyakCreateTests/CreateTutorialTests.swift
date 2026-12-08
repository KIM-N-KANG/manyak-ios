import Foundation
import ManyakAnalytics
import ManyakTesting
import Testing

@testable import ManyakCommon
@testable import ManyakCreate

@MainActor
@Suite("간편 제작 첫 진입 안내")
struct CreateTutorialTests {
    private let suiteName = "test.create-tutorial.\(UUID())"

    @Test("기록은 Android와 같은 키에 마친 단계 값으로 남고 새 인스턴스에서도 읽힌다")
    func storeKeepsFinishedStage() throws {
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        #expect(CreateTutorialStore.stageKey == "create_tutorial_stage")
        #expect(CreateTutorialStore(defaults: defaults).finished == nil)

        CreateTutorialStore(defaults: defaults).recordFinished("additional-info")
        #expect(CreateTutorialStore(defaults: defaults).finished == "additional-info")
        #expect(defaults.string(forKey: "create_tutorial_stage") == "additional-info")
    }

    @Test("키워드 화면은 초안을 읽은 뒤 생성 요청, 삭제 확인, 저장 충돌, 이탈 확인이 없을 때만 안내를 받는다")
    func keywordScreen() {
        var state = KeywordState()
        #expect(state.tutorialScreen == .keyword)
        state.draftLoad = .loading
        #expect(state.tutorialScreen == nil)
        state.draftLoad = .failed
        #expect(state.tutorialScreen == nil)

        for change in [
            { (state: inout KeywordState) in state.isGenerating = true },
            { $0.pendingRemoval = 1 },
            { $0.draftSave.conflictVersion = 3 },
            { $0.exitPrompt = .unsavedInput },
        ] {
            var blocked = KeywordState()
            change(&blocked)
            #expect(blocked.tutorialScreen == nil)
        }
    }

    @Test("스토리라인 화면은 결과가 보이고 실패, 키워드 시트, 저장 충돌, 이탈 확인, 거쳐 간 이어 만들기가 없을 때만 안내를 받는다")
    func storylineScreen() {
        var state = StorylineState()
        #expect(state.tutorialScreen == nil)
        state.phase = .generating
        #expect(state.tutorialScreen == nil)
        state.phase = .loaded
        #expect(state.tutorialScreen == nil)
        state.generation = Fixture.generation
        #expect(state.tutorialScreen == .storyline)

        for change in [
            { (state: inout StorylineState) in state.hasGenerationError = true },
            { $0.keywordsSheet = .loading },
            { $0.draftSave.conflictVersion = 3 },
            { $0.exitPrompt = .savedDraft },
            { $0.skipsTutorial = true },
        ] {
            var blocked = state
            change(&blocked)
            #expect(blocked.tutorialScreen == nil)
        }
    }

    @Test("추가 정보 화면은 복구 뒤 완성 요청, 다시 고르기 확인, 저장 충돌, 이탈 확인이 없을 때만 안내를 받는다")
    func additionalInfoScreen() {
        var state = AdditionalInfoState()
        #expect(state.tutorialScreen == nil)
        state.phase = .loaded
        #expect(state.tutorialScreen == .additionalInfo)

        for change in [
            { (state: inout AdditionalInfoState) in state.isSubmitting = true },
            { $0.isReselectConfirmationPresented = true },
            { $0.draftSave.conflictVersion = 3 },
            { $0.exitPrompt = .unsavedChanges },
        ] {
            var blocked = state
            change(&blocked)
            #expect(blocked.tutorialScreen == nil)
        }
    }

    @Test(
        "장르 뒤 조사는 받침이 없거나 ㄹ 받침이면 로, 다른 받침이면 으로, 한글이 아니면 로다",
        arguments: [
            ("판타지", "로"), ("스릴러", "로"), ("일상물", "로"), ("액션", "으로"), ("로맨스, 무협", "으로"), ("SF", "로"),
            ("", "로"),
        ]
    )
    func directionParticle(word: String, particle: String) {
        #expect(CreateTutorialText.directionParticle(after: word) == particle)
    }

    @Test("스토리라인 단계 문구는 요청의 장르를 쉼표로 잇고 모르면 장르라고 쓴다")
    func storylineMessage() {
        let command = StorylineGenerationCommand(
            requestId: "r1",
            genreTagIds: [1, 9, 2],
            customGenreTags: ["오컬트"],
            protagonist: .init(name: nil, gender: nil, featureTagIds: [], customTags: []),
            supportingCharacters: []
        )
        let genres = CreateTutorialText.genres(of: command, names: [1: "로맨스", 2: "판타지"])
        #expect(genres == ["로맨스", "판타지", "오컬트"])
        #expect(
            CreateTutorialText.storylineMessage(genres: genres)
                == "로맨스, 판타지, 오컬트로 만든 스토리라인 3개예요.\n마음에 드는 하나를 골라 주세요."
        )
        #expect(CreateTutorialText.storylineMessage(genres: []).hasPrefix("장르로 만든"))
        #expect(CreateTutorialText.genres(of: nil, names: [:]).isEmpty)
    }

    @Test("간편 제작 화면은 마지막 완성 중 단계 문구를 갖지 않는다")
    func createOwnsFunnelStages() {
        #expect(CreateTutorialText.content(for: .completing, genres: []) == nil)
        #expect(CreateTutorialText.content(for: .intro, genres: [])?.secondary == "건너뛰기")
        #expect(CreateTutorialText.content(for: .keyword, genres: [])?.secondary == nil)
    }

    @Test("카드로 이어서 추가 정보까지 거쳐 간 스토리라인은 안내를 열지 않고, 고르기 전이면 연다", arguments: [1, nil])
    func forwardedStoryline(selected: Int?) async throws {
        let opened = try CreationDatabase.inMemory()
        let repository = CreationProgressRepository(
            records: CreationRecordStore(open: { opened }),
            serverDrafts: FakeServerDrafts(),
            currentOwnerId: { "a" }
        )
        _ = await repository.saveResult(
            StorylineSessionResult(
                generation: Fixture.generation,
                command: Fixture.command,
                progress: CreationProgress(selectedStorylineIndex: selected)
            ),
            draftId: "d1",
            serverDraftVersion: 7
        )
        let analytics = CreateAnalyticsLog()
        let store = StorylineStore(
            draftId: "d1",
            resume: .device,
            requests: FakeStorylineRequests(),
            records: repository,
            catalog: FakeKeywordCatalog(),
            sessions: SimpleCreationSessions(),
            analytics: analytics,
            clock: ManualClock()
        )
        store.send(.appeared)
        #expect(await waitUntil { store.state.phase == .loaded })
        #expect(store.state.tutorialScreen == (selected == nil ? .storyline : nil))
    }

    @Test("키워드 화면의 안내 절차는 기기 기록을 읽어 열고 노출을 분석 이벤트로 보낸다")
    func keywordStoreReportsTutorial() async throws {
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let analytics = CreateAnalyticsLog()
        let clock = ManualClock()
        let opened = try CreationDatabase.inMemory()
        let store = KeywordStore(
            draftId: "d1",
            resume: nil,
            catalog: FakeKeywordCatalog(),
            drafts: CreationProgressRepository(
                records: CreationRecordStore(open: { opened }),
                serverDrafts: FakeServerDrafts(),
                currentOwnerId: { "a" }
            ),
            sessions: SimpleCreationSessions(),
            analytics: analytics,
            clock: clock,
            tutorial: CreateTutorialStore(defaults: defaults)
        )
        let drive = Task { await store.tutorial.drive(screen: store.state.tutorialScreen) }
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        clock.advance(by: CreateTutorialController.openDelay)
        await drive.value
        #expect(store.tutorial.stage == .intro)
        #expect(analytics.events.last == AnalyticsEvent("client_storyCreate_tutorialStep_viewed", ["stage": "intro"]))

        store.tutorial.primary()
        #expect(CreateTutorialStore(defaults: defaults).finished == "intro")
    }
}

private enum Fixture {
    static let command = StorylineGenerationCommand(
        requestId: "r1",
        genreTagIds: [1],
        protagonist: .init(name: nil, gender: nil, featureTagIds: [101], customTags: []),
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
}
