import Foundation
import ManyakAnalytics
import ManyakTesting
import Observation
import Synchronization
import Testing

@testable import ManyakCommon
@testable import ManyakCreate

@MainActor
@Suite("추가 정보 단계 Store")
struct AdditionalInfoStoreTests {
    private let analytics = CreateAnalyticsLog()
    private let sessions = SimpleCreationSessions()
    private let artStyles = FakeArtStyles()
    private let policy = FakePolicy()
    private let trials = FakeTrials()
    private let members = FakeMemberCredit()
    private let attendance = FakeAttendanceClaimer()
    private let clock = ManualClock()
    private let completions = FakeCompletionRequests()
    private let owner = OwnerBox("a")
    private let serverDrafts = FakeServerDrafts()
    private let database: CreationRecordStore
    private let repository: CreationProgressRepository

    init() throws {
        let opened = try CreationDatabase.inMemory()
        database = CreationRecordStore(open: { opened })
        let owner = owner
        repository = CreationProgressRepository(
            records: database,
            serverDrafts: serverDrafts,
            completionRequests: completions,
            trials: trials,
            analytics: analytics,
            clock: ManualClock(),
            currentOwnerId: { owner.value }
        )
    }

    private func makeStore(index: Int = 1) -> (AdditionalInfoStore, CreateCollectedEffects<AdditionalInfoEffect>) {
        let store = AdditionalInfoStore(
            draftId: "d1",
            storylineIndex: index,
            records: repository,
            artStyles: artStyles,
            sessions: sessions,
            policy: policy,
            trials: trials,
            members: members,
            attendance: attendance,
            analytics: analytics,
            clock: clock
        )
        return (store, CreateCollectedEffects(store.effects()))
    }

    /// 스토리라인 단계에서 두 번째 스토리라인을 고르고 넘어온 Store입니다.
    private func openedStore(
        progress: CreationProgress = CreationProgress(selectedStorylineIndex: 1)
    ) async -> (AdditionalInfoStore, CreateCollectedEffects<AdditionalInfoEffect>) {
        sessions.open(draftId: "d1")
        sessions.updateStorylines(
            StorylineSessionResult(generation: Fixture.generation, command: Fixture.command, progress: progress),
            draftId: "d1"
        )
        let (store, effects) = makeStore()
        store.send(.appeared)
        _ = await waitUntil { store.state.phase == .loaded && store.state.artStyles != .loading }
        return (store, effects)
    }

    private var progress: CreationProgress? { sessions.storylines(draftId: "d1")?.progress }

    @Test("세션의 결과로 열고 빈 입력 한 행, 고른 스토리라인의 추천, 공개로 시작한다")
    func opensFromSession() async {
        let (store, _) = await openedStore()

        #expect(store.state.storyline == "두 번째 이야기")
        #expect(store.state.recommendations == ["비 오는 밤으로", "반전 결말"])
        #expect(store.state.inputs.map(\.text) == [""])
        #expect(store.state.isPublic)
        #expect(store.state.artStyle == nil)
        #expect(store.state.artStyles == .loaded(FakeArtStyles.styles))
        #expect(artStyles.calls == 1)
        #expect(analytics.names.first == "client_storyCreate_step_viewed")
    }

    @Test("입력과 추천, 화풍, 공개 범위를 바꾸면 세션의 진행에 옮겨 적는다")
    func mirrorsProgress() async {
        let (store, _) = await openedStore()

        store.send(.toggleRecommendation("반전 결말"))
        store.send(.editInput(id: 0, text: "서울이 배경"))
        store.send(.addInput)
        store.send(.selectArtStyle("ANIME"))
        store.send(.setPublic(false))

        #expect(
            await waitUntil {
                progress
                    == CreationProgress(
                        selectedStorylineIndex: 1,
                        additionalInfoInputs: ["서울이 배경", ""],
                        selectedRecommendations: ["반전 결말"],
                        artStyle: "ANIME",
                        visibility: "PRIVATE"
                    )
            }
        )
        store.send(.toggleRecommendation("반전 결말"))
        store.send(.setPublic(true))
        #expect(await waitUntil { progress?.selectedRecommendations == [] && progress?.visibility == nil })
        #expect(
            analytics.names.filter { $0 == "client_storyCreate_recommendedInfo_clicked" }.count == 2
        )
    }

    @Test("입력은 열 행과 행마다 100자까지다")
    func limitsInputs() async {
        let (store, _) = await openedStore()

        for _ in 0..<12 { store.send(.addInput) }
        store.send(.editInput(id: 0, text: String(repeating: "가", count: 120)))

        #expect(await waitUntil { store.state.inputs.count == 10 && store.state.inputs[0].text.count == 100 })
        #expect(!store.state.canAddInput)
        #expect(analytics.names.filter { $0 == "client_storyCreate_additionalInfoAddButton_clicked" }.count == 9)
    }

    @Test("행을 지우면 남은 행의 ID와 글자를 그대로 두고 마지막 행도 지울 수 있다")
    func removesInputs() async {
        let (store, _) = await openedStore(
            progress: CreationProgress(selectedStorylineIndex: 1, additionalInfoInputs: ["a", "b", "c"])
        )

        store.send(.removeInput(id: 1))
        #expect(await waitUntil { store.state.inputs.map(\.text) == ["a", "c"] })
        #expect(store.state.inputs.map(\.id) == [0, 2])
        store.send(.removeInput(id: 0))
        store.send(.removeInput(id: 2))
        #expect(await waitUntil { store.state.inputs.isEmpty && progress?.additionalInfoInputs == [] })
        store.send(.addInput)
        #expect(await waitUntil { store.state.inputs.map(\.id) == [3] })
    }

    @Test("화풍 없이 완성을 누르면 안내만 보이고 화풍을 고르면 내린다. 고르면 완성을 알린다")
    func requiresArtStyle() async {
        let (store, effects) = await openedStore()

        store.send(.complete)
        #expect(await waitUntil { store.state.showsArtStyleRequired })
        #expect(effects.received.isEmpty)
        store.send(.selectArtStyle("WEBTOON"))
        #expect(await waitUntil { !store.state.showsArtStyleRequired })
        store.send(.complete)
        #expect(await waitUntil { effects.received == [.complete(draftId: "d1")] })
    }

    @Test("완성하면 고른 추천 뒤에 비어 있지 않은 입력을 실은 요청을 기기에 남겨 보내고 세션을 비운 뒤 제작 탭으로 돌아간다")
    func submitsCompletion() async throws {
        let (store, effects) = await openedStore()
        store.send(.toggleRecommendation("반전 결말"))
        store.send(.editInput(id: 0, text: "  서울이 배경 "))
        store.send(.addInput)
        store.send(.selectArtStyle("ANIME"))
        store.send(.setPublic(false))
        store.send(.complete)

        #expect(await waitUntil { effects.received == [.complete(draftId: "d1")] })
        #expect(await waitUntil { completions.completions.waitingCount == 1 })
        let sent = try #require(completions.sentCommands.first)
        #expect(sent.simpleCreationId == 42)
        #expect(sent.storylineId == 2)
        #expect(sent.additionalInfos == ["반전 결말", "서울이 배경"])
        #expect(sent.artStyle == "ANIME")
        #expect(sent.visibility == "PRIVATE")
        #expect(sent.draftId == "d1")
        #expect(try await database.completionRequests(ownerId: "a").map(\.requestId) == [sent.requestId])
        #expect(sessions.storylines(draftId: "d1") == nil)
        #expect(analytics.names.contains("client_storyCreate_storyCompletion_requested"))
    }

    @Test("요청을 기기에 남기지 못하면 보내지 않고 입력을 둔 채 알리며, 다시 누르면 같은 요청 ID로 보낸다")
    func keepsInputWhenSubmissionFails() async throws {
        let (store, effects) = await openedStore()
        store.send(.selectArtStyle("ANIME"))
        _ = await waitUntil { store.state.artStyle == "ANIME" }
        owner.value = nil
        store.send(.complete)

        #expect(await waitUntil { effects.received == [.completionFailed] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(!store.state.isSubmitting)
        #expect(completions.sentCommands.isEmpty)
        #expect(analytics.names.contains("client_storyCreate_completeError_shown"))
        let first = try #require(sessions.storylines(draftId: "d1")?.completion)

        owner.value = "a"
        store.send(.complete)
        #expect(await waitUntil { effects.received.last == .complete(draftId: "d1") })
        #expect(await waitUntil { completions.completions.waitingCount == 1 })
        #expect(completions.sentCommands.map(\.requestId) == [first.requestId])
    }

    @Test("앞선 임시 저장을 기다려 완성 요청을 남기는 동안에는 입력을 바꾸거나 닫지 않는다")
    func ignoresEditsWhileSubmitting() async throws {
        serverDrafts.saveDelay = .seconds(1)
        let (store, effects) = await openedStore()
        store.send(.editInput(id: 0, text: "서울이 배경"))
        store.send(.selectArtStyle("ANIME"))
        store.send(.saveDraft)
        store.send(.complete)
        #expect(await waitUntil { store.state.isSubmitting })

        store.send(.editInput(id: 0, text: "부산이 배경"))
        store.send(.close)
        #expect(await waitUntil { effects.received.contains(.complete(draftId: "d1")) })
        #expect(!effects.received.contains(.close))
        #expect(store.state.inputs.map(\.text) == ["서울이 배경"])
        #expect(await waitUntil { completions.completions.waitingCount == 1 })
        #expect(completions.sentCommands.first?.additionalInfos == ["서울이 배경"])
    }

    @Test("화풍 목록을 받지 못하면 실패로 두고 다시 불러오면 목록을 받는다")
    func retriesArtStyles() async {
        artStyles.fails = true
        let (store, _) = await openedStore()
        #expect(store.state.artStyles == .failed)

        artStyles.fails = false
        store.send(.retryArtStyles)
        #expect(await waitUntil { store.state.artStyles == .loaded(FakeArtStyles.styles) })
        #expect(artStyles.calls == 2)
    }

    @Test("입력이 없으면 확인 없이 돌아가고 선택만 지우며 화풍과 공개 범위는 남긴다")
    func reselectsWithoutConfirmation() async {
        let (store, effects) = await openedStore(
            progress: CreationProgress(selectedStorylineIndex: 1, additionalInfoInputs: ["  "], artStyle: "ANIME")
        )
        store.send(.setPublic(false))
        store.send(.reselect)

        #expect(await waitUntil { effects.received == [.returnToStoryline] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(!store.state.isReselectConfirmationPresented)
        #expect(progress == CreationProgress(artStyle: "ANIME", visibility: "PRIVATE"))
        #expect(analytics.names.last == "client_storyCreate_backToStorylineButton_clicked")
    }

    @Test("입력이 있으면 확인을 열고 닫으면 그대로, 확정하면 추가 정보를 지우고 돌아간다")
    func reselectsWithConfirmation() async {
        let (store, effects) = await openedStore(
            progress: CreationProgress(
                selectedStorylineIndex: 1,
                selectedRecommendations: ["비 오는 밤으로"],
                artStyle: "ANIME"
            )
        )
        store.send(.reselect)
        #expect(await waitUntil { store.state.isReselectConfirmationPresented })
        store.send(.dismissReselect)
        #expect(await waitUntil { !store.state.isReselectConfirmationPresented })
        #expect(progress?.selectedRecommendations == ["비 오는 밤으로"])

        store.send(.reselect)
        store.send(.confirmReselect)
        #expect(await waitUntil { effects.received == [.returnToStoryline] })
        #expect(progress == CreationProgress(artStyle: "ANIME"))
        // 떠난 뒤의 입력은 비운 진행을 다시 채우지 않습니다.
        store.send(.editInput(id: 0, text: "늦은 입력"))
        try? await Task.sleep(for: .milliseconds(50))
        #expect(progress == CreationProgress(artStyle: "ANIME"))
    }

    @Test("세션이 비었으면 기기 기록에서 채우고 없는 추천 선택은 버리며 탭 순번은 범위 안으로 맞춘다")
    func restoresFromRecord() async {
        _ = await repository.saveResult(
            StorylineSessionResult(
                generation: Fixture.generation,
                command: Fixture.command,
                progress: CreationProgress(
                    selectedStorylineIndex: 1,
                    activeStorylineIndex: 9,
                    additionalInfoInputs: ["저장된 입력"],
                    selectedRecommendations: ["첫 추천", "사라진 추천"],
                    artStyle: "WEBTOON",
                    visibility: "PRIVATE"
                )
            ),
            draftId: "d1",
            serverDraftVersion: 7
        )
        let (store, _) = makeStore()
        store.send(.appeared)

        #expect(await waitUntil { store.state.phase == .loaded })
        #expect(store.state.inputs.map(\.text) == ["저장된 입력"])
        #expect(store.state.selectedRecommendations == ["첫 추천"])
        #expect(store.state.artStyle == "WEBTOON")
        #expect(!store.state.isPublic)
        #expect(sessions.serverDraftVersion == 7)
        #expect(progress?.selectedRecommendations == ["첫 추천"])
        #expect(progress?.activeStorylineIndex == 2)
        #expect(sessions.storylines(draftId: "d1")?.command == Fixture.command)
    }

    @Test("기기 기록에 결과가 없거나 순번이 범위 밖이면 스토리라인 단계로 돌아간다")
    func returnsWhenNothingToRestore() async {
        let (store, effects) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { effects.received == [.returnToStoryline] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.phase == .restoring)

        sessions.updateStorylines(
            StorylineSessionResult(generation: Fixture.generation, command: Fixture.command, progress: .init()),
            draftId: "d1"
        )
        let (outOfRange, outOfRangeEffects) = makeStore(index: 5)
        outOfRange.send(.appeared)
        #expect(await waitUntil { outOfRangeEffects.received == [.returnToStoryline] })
    }

    @Test("닫으면 결과가 남는다고 확인하고, 저장 뒤 바꾼 입력이 있으면 사라진다고 확인한다")
    func closeConfirms() async {
        let (store, effects) = await openedStore()
        sessions.markStorylinesSaved(draftId: "d1")
        #expect(store.exitWarning == .savedDraft)
        store.send(.close)
        #expect(await waitUntil { store.state.exitPrompt == .savedDraft })
        store.send(.dismissClose)
        #expect(await waitUntil { store.state.exitPrompt == nil })

        store.send(.editInput(id: 0, text: "서울이 배경"))
        #expect(await waitUntil { store.exitWarning == .unsavedChanges })
        store.send(.close)
        #expect(await waitUntil { store.state.exitPrompt == .unsavedChanges })
        #expect(effects.received.isEmpty)
        #expect(sessions.draftId == "d1")
        #expect(!analytics.names.contains("client_storyCreate_exitButton_clicked"))
    }

    @Test("확인에서 나가면 세션을 비우고 이탈을 단계와 함께 기록한다")
    func confirmLeaves() async {
        let (store, effects) = await openedStore()
        store.send(.close)
        #expect(await waitUntil { store.state.exitPrompt != nil })
        store.send(.confirmClose)
        #expect(await waitUntil { effects.received == [.close] })
        #expect(sessions.draftId == nil)
        #expect(
            analytics.events.last
                == AnalyticsEvent(
                    "client_storyCreate_exitButton_clicked",
                    ["step_name": .string("additionalInfo"), "step_number": .int(3)]
                )
        )
    }

    @Test("완성 비용은 정가를 받은 뒤 보이고 체험이 남았으면 무료로 표시한다")
    func completionCost() async {
        let (store, _) = await openedStore()
        #expect(store.completionCost == nil)

        policy.policy = Self.policy
        #expect(store.completionCost == StoryCompletionCost(price: 1_500, isFree: false))
        trials.trials = Self.trials(storyCreationUsed: 0)
        #expect(store.completionCost == StoryCompletionCost(price: 1_500, isFree: true))
    }

    private static let policy = CreditPolicy(
        signupReward: 0,
        inviteReward: 0,
        inviteMonthlyCap: 0,
        attendanceReward: 0,
        storyCreationCost: 1_500,
        chatImageCost: 0
    )

    private static func trials(storyCreationUsed: Int) -> Trials {
        Trials(
            chatTurn: .init(used: 0, limit: 0),
            chatImage: .init(used: 0, limit: 0),
            storyCreation: .init(used: storyCreationUsed, limit: 1),
            storylineGeneration: .init(used: 0, limit: 0)
        )
    }

    @Test("스토리라인 단계가 다시 열려 고르면 추가 정보 단계가 바꾼 화풍과 공개 범위를 지킨다")
    func storylineKeepsArtStyleAfterReselect() async {
        let (store, _) = await openedStore()
        store.send(.selectArtStyle("ANIME"))
        store.send(.setPublic(false))
        store.send(.reselect)
        #expect(await waitUntil { progress?.selectedStorylineIndex == nil && progress?.artStyle == "ANIME" })

        let storyline = StorylineStore(
            draftId: "d1",
            resume: .device,
            requests: FakeStorylineRequests(),
            records: repository,
            catalog: FakeKeywordCatalog(),
            sessions: sessions,
            analytics: analytics,
            clock: ManualClock()
        )
        let storylineEffects = CreateCollectedEffects(storyline.effects())
        storyline.send(.appeared)
        #expect(await waitUntil { storyline.state.phase == .loaded })
        storyline.send(.selectTab(2))
        storyline.send(.select)
        #expect(
            await waitUntil { storylineEffects.received == [.openAdditionalInfo(draftId: "d1", storylineIndex: 2)] }
        )
        #expect(
            progress
                == CreationProgress(
                    selectedStorylineIndex: 2,
                    activeStorylineIndex: 2,
                    artStyle: "ANIME",
                    visibility: "PRIVATE"
                )
        )
    }

    @Test("화풍 목록 응답은 미리보기가 없으면 nil이고 설명은 읽지 않는다")
    func decodesArtStyles() throws {
        let styles = try JSONDecoder().decode(
            [ArtStyleDTO].self,
            from: Data(
                #"[{"code":"NONE","name":"없음","description":"d","previewImageUrl":null},"#
                    .appending(#"{"code":"ANIME","name":"애니","previewImageUrl":"https://a.b/c.webp"}]"#)
                    .utf8
            )
        )
        #expect(
            styles.map(\.entity) == [
                ArtStyle(code: "NONE", name: "없음", previewImageURL: nil),
                ArtStyle(code: "ANIME", name: "애니", previewImageURL: URL(string: "https://a.b/c.webp")),
            ]
        )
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
            .init(id: 1, storyline: "첫 번째 이야기", recommendedInfos: [.init(id: 11, text: "첫 추천")]),
            .init(
                id: 2,
                storyline: "두 번째 이야기",
                recommendedInfos: [.init(id: 21, text: "비 오는 밤으로"), .init(id: 22, text: "반전 결말")]
            ),
            .init(id: 3, storyline: "세 번째 이야기"),
        ]
    )
}

final class FakeArtStyles: ArtStyleCatalogSource, Sendable {
    static let styles = [
        ArtStyle(code: "ANIME", name: "애니메이션", previewImageURL: nil),
        ArtStyle(code: "WEBTOON", name: "웹툰", previewImageURL: nil),
    ]

    private let state = Mutex((fails: false, calls: 0))

    var fails: Bool {
        get { state.withLock { $0.fails } }
        set { state.withLock { $0.fails = newValue } }
    }
    var calls: Int { state.withLock { $0.calls } }

    func artStyles() async throws(CancellationError) -> DomainResult<[ArtStyle]> {
        state.withLock { state in
            state.calls += 1
            return state.fails ? .failure(.network) : .success(Self.styles)
        }
    }
}

@MainActor
@Observable
final class FakePolicy: CreditPolicyAccess {
    var policy: CreditPolicy?
}

@MainActor
@Observable
final class FakeTrials: TrialsAccess {
    var trials: Trials?
    private(set) var refreshCalls = 0

    func refresh() async throws(CancellationError) {
        refreshCalls += 1
    }
}
