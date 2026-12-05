import Foundation
import ManyakAnalytics
import ManyakTesting
import Testing

@testable import ManyakCommon
@testable import ManyakCreate

@MainActor
@Suite("추가 정보 단계의 이프 부족")
struct AdditionalInfoShortageTests {
    private let analytics = CreateAnalyticsLog()
    private let sessions = SimpleCreationSessions()
    private let policy = FakePolicy()
    private let trials = FakeTrials()
    private let members = FakeMemberCredit()
    private let attendance = FakeAttendanceClaimer()
    private let serverDrafts = FakeServerDrafts()
    private let database: CreationRecordStore
    private let repository: CreationProgressRepository

    init() throws {
        let opened = try CreationDatabase.inMemory()
        database = CreationRecordStore(open: { opened })
        repository = CreationProgressRepository(
            records: database,
            serverDrafts: serverDrafts,
            completionRequests: FakeCompletionRequests(),
            trials: trials,
            analytics: analytics,
            clock: ManualClock(),
            currentOwnerId: { "a" }
        )
    }

    /// 스토리라인을 고르고 넘어온 Store입니다.
    private func openedStore() async -> (AdditionalInfoStore, CreateCollectedEffects<AdditionalInfoEffect>) {
        sessions.open(draftId: "d1")
        sessions.updateStorylines(
            StorylineSessionResult(
                generation: Self.generation,
                command: Self.command,
                progress: CreationProgress(selectedStorylineIndex: 0)
            ),
            draftId: "d1"
        )
        let store = AdditionalInfoStore(
            draftId: "d1",
            storylineIndex: 0,
            records: repository,
            artStyles: FakeArtStyles(),
            sessions: sessions,
            policy: policy,
            trials: trials,
            members: members,
            attendance: attendance,
            analytics: analytics,
            clock: ManualClock()
        )
        let effects = CreateCollectedEffects(store.effects())
        store.send(.appeared)
        _ = await waitUntil { store.state.phase == .loaded && store.state.artStyles != .loading }
        return (store, effects)
    }

    private static let command = StorylineGenerationCommand(
        requestId: "r1",
        genreTagIds: [1],
        protagonist: .init(name: nil, gender: nil, featureTagIds: [101], customTags: []),
        supportingCharacters: []
    )
    private static let generation = StorylineGeneration(
        simpleCreationId: 42,
        storylines: [.init(id: 1, storyline: "첫 번째 이야기")]
    )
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

    /// 정가 1,500에 체험을 다 쓴 회원입니다.
    private func usePaidCost(balance: Int?, attendedToday: Bool = false) {
        policy.policy = Self.policy
        trials.trials = Self.trials(storyCreationUsed: 1)
        members.memberCredit = balance.map { MemberCredit(balance: $0, attendedToday: attendedToday) }
    }

    /// 잔액이 모자란 채 화풍을 고르고 완성을 눌러 이프 부족 시트를 연 Store입니다.
    private func shortStore() async -> (AdditionalInfoStore, CreateCollectedEffects<AdditionalInfoEffect>) {
        usePaidCost(balance: 300)
        let (store, effects) = await openedStore()
        store.send(.editInput(id: 0, text: "서울이 배경"))
        store.send(.selectArtStyle("ANIME"))
        store.send(.complete)
        _ = await waitUntil { store.state.shortage.isPresented }
        return (store, effects)
    }

    @Test("체험을 다 쓰고 아는 잔액이 정가보다 적으면 요청 없이 입력을 둔 채 이프 부족 시트를 연다")
    func precheckOpensShortage() async throws {
        let (store, effects) = await shortStore()

        #expect(store.state.shortage.sheet?.showsAttendance == true)
        #expect(!store.state.isSubmitting)
        #expect(store.state.inputs.map(\.text) == ["서울이 배경"])
        #expect(effects.received.isEmpty)
        #expect(try await database.completionRequests(ownerId: "a").isEmpty)
        #expect(sessions.storylines(draftId: "d1") != nil)
        let shown = try #require(analytics.events.first { $0.name == "client_creditShortageDialog_shown" })
        #expect(shown.properties["trigger"] == .string("story_create"))
        // 시트를 열 때 잔액과 출석 여부를 다시 읽습니다.
        #expect(await waitUntil { members.refreshes.waitingCount == 1 })
    }

    @Test(
        "잔액, 정가나 체험 사용량을 모르거나 체험이 남았거나 잔액이 정가 이상이면 막지 않고 보낸다",
        arguments: ["balanceUnknown", "policyUnknown", "trialsUnknown", "free", "enough"]
    )
    func precheckAllows(_ condition: String) async {
        usePaidCost(balance: condition == "enough" ? 1_500 : 300)
        switch condition {
        case "balanceUnknown": members.memberCredit = nil
        case "policyUnknown": policy.policy = nil
        case "trialsUnknown": trials.trials = nil
        case "free": trials.trials = Self.trials(storyCreationUsed: 0)
        default: break
        }
        let (store, effects) = await openedStore()
        store.send(.selectArtStyle("ANIME"))
        store.send(.complete)

        #expect(await waitUntil { effects.received == [.complete(draftId: "d1")] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(!store.state.shortage.isPresented)
    }

    @Test("충전을 누르면 임시 저장과 같은 저장을 기다려 남은 뒤 세션을 비우고 시트를 닫으며 충전을 연다")
    func chargeSavesThenLeaves() async throws {
        let (store, effects) = await shortStore()
        serverDrafts.saveDelay = .milliseconds(200)
        store.send(.shortage(.charge))

        #expect(await waitUntil { store.state.shortage.sheet?.phase == .charging })
        #expect(effects.received.isEmpty)
        #expect(await waitUntil { effects.received == [.openCreditCharge] })
        #expect(await waitUntil { !store.state.shortage.isPresented })
        #expect(serverDrafts.saved.count == 1)
        #expect(sessions.storylines(draftId: "d1") == nil)
        #expect(analytics.names.contains("client_creditShortageDialog_chargeButton_clicked"))
        #expect(try await database.completionRequests(ownerId: "a").isEmpty)
    }

    @Test("충전 저장을 기다리는 사이 외부 진입이 오면 저장은 끝내되 떠나지 않고 시트만 닫아 퍼널을 계속 쓴다")
    func externalEntryCancelsChargeWhileSaving() async {
        let (store, effects) = await shortStore()
        serverDrafts.saveDelay = .milliseconds(300)
        store.send(.shortage(.charge))
        #expect(await waitUntil { store.state.shortage.sheet?.phase == .charging })
        store.send(.dismissForExternalEntry)

        #expect(await waitUntil { !store.state.shortage.isPresented })
        #expect(await waitUntil { serverDrafts.saved.count == 1 })
        try? await Task.sleep(for: .milliseconds(100))
        #expect(!effects.received.contains(.openCreditCharge))
        #expect(sessions.storylines(draftId: "d1") != nil)
        store.send(.editInput(id: 0, text: "부산이 배경"))
        #expect(await waitUntil { store.state.inputs.map(\.text) == ["부산이 배경"] })
        store.send(.close)
        #expect(await waitUntil { store.state.exitPrompt == .unsavedChanges })
        store.send(.confirmClose)
        #expect(await waitUntil { effects.received.contains(.close) })
    }

    @Test("저장이 실패하면 알리고 시트를 두며, 충돌이면 시트를 닫고 확인을 연다. 둘 다 떠나지 않고 입력을 둔다")
    func chargeKeepsSheetWhenSaveFails() async {
        let (store, effects) = await shortStore()
        serverDrafts.saveResults = [.failure(.network)]
        store.send(.shortage(.charge))

        #expect(await waitUntil { effects.received == [.draftNotice(.failed(.general))] })
        #expect(await waitUntil { store.state.shortage.sheet?.phase == .idle })
        #expect(sessions.storylines(draftId: "d1") != nil)

        serverDrafts.details["d1"] = ServerDraftDetail(version: 8, content: .unreadable)
        serverDrafts.saveResults = [.failure(.server(status: 409, code: "DRAFT_VERSION_CONFLICT", requestId: nil))]
        store.send(.shortage(.charge))

        #expect(await waitUntil { store.state.draftSave.conflictVersion == 8 })
        #expect(await waitUntil { !store.state.shortage.isPresented })
        #expect(!effects.received.contains(.openCreditCharge))
        #expect(store.state.inputs.map(\.text) == ["서울이 배경"])
    }

    @Test("출석에 성공하면 결과를 알리고 시트를 닫으며, 외부 진입은 입력을 둔 채 시트를 닫는다")
    func attendanceAndExternalEntryCloseSheet() async {
        let (store, effects) = await shortStore()
        store.send(.shortage(.claimAttendance))
        #expect(await waitUntil { attendance.calls.waitingCount == 1 })
        attendance.calls.resolve(.success(.rewarded(amount: 700)))

        #expect(await waitUntil { effects.received == [.attendance(.rewarded(amount: 700))] })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(!store.state.shortage.isPresented)
        #expect(analytics.names.contains("client_creditShortageDialog_attendanceButton_clicked"))

        store.send(.complete)
        #expect(await waitUntil { store.state.shortage.isPresented })
        store.send(.dismissForExternalEntry)
        #expect(await waitUntil { !store.state.shortage.isPresented })
        #expect(store.state.inputs.map(\.text) == ["서울이 배경"])
        #expect(sessions.storylines(draftId: "d1") != nil)
    }
}
