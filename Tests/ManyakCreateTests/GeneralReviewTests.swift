import Foundation
import ManyakAnalytics
import ManyakTesting
import Synchronization
import Testing

@testable import ManyakCommon
@testable import ManyakCreate

@MainActor
@Suite("일반 제작 입력 복원과 수정 본문")
struct GeneralStoryRestoreTests {
    @Test("보낸 입력을 다시 받으면 같은 칸으로 푼다")
    func roundTrip() throws {
        let form = GeneralCreateStoreTests.validForm
        let restored = GeneralStoryRestore.restore(try GeneralReviewFixtures.content(form), matchByPosition: true)
        #expect(restored.form.title == form.title)
        #expect(restored.form.oneLineIntro == form.oneLineIntro)
        #expect(restored.form.world == form.world)
        #expect(restored.form.progression == form.progression)
        #expect(restored.form.descriptionRatio == form.descriptionRatio)
        #expect(restored.form.protagonist.name == form.protagonist.name)
        #expect(restored.form.protagonist.gender == form.protagonist.gender)
        #expect(restored.form.protagonist.feature == form.protagonist.feature)
        #expect(restored.form.supporting.map(\.name) == form.supporting.map(\.name))
        #expect(restored.form.supporting.map(\.gender) == form.supporting.map(\.gender))
        #expect(restored.form.startSettings.map(\.name) == form.startSettings.map(\.name))
        #expect(restored.form.startSettings.map(\.suggestedInputs) == form.startSettings.map(\.suggestedInputs))
        #expect(restored.form.genres == form.genres)
        #expect(restored.characterLinks == restored.form.supporting.map(\.id))
    }

    @Test("빠지거나 타입이 다른 값은 빈 값으로 읽는다")
    func lenientDecoding() throws {
        let json = """
            {"title": "제목", "genres": null, "visibility": 3,
             "characters": [{"name": "도하람", "images": [{"id": "i1", "imageUrl": "https://example.com/a.jpg"}]}],
             "startSettings": [{"endings": [{"name": "끝", "requirement": {"minTurns": 10}}]}]}
            """
        let content = try JSONDecoder().decode(GeneralStoryContent.self, from: Data(json.utf8))
        #expect(content.title == "제목")
        #expect(content.genres.isEmpty)
        #expect(content.visibility == "PRIVATE")
        #expect(content.characters.first?.images.first?.imageName == "")
        #expect(content.startSettings.first?.endings.first?.minTurns == 10)
        #expect(content.startSettings.first?.endings.first?.achievementCondition == "")
    }

    @Test("수정은 바뀐 필드만 싣고 반려 뒤에는 서버 ID와 함께 모든 필드를 싣는다")
    func patch() throws {
        let content = try GeneralReviewFixtures.serverContent()
        let restored = GeneralStoryRestore.restore(content, matchByPosition: false)
        let base = GeneralEditBase(storyId: "st1", restored: restored, content: content, sendAll: false)
        #expect(base.isUnchanged(restored.form))
        #expect(base.patch(restored.form).isEmpty)

        var form = restored.form
        form.title = "새 제목"
        let patch = base.patch(form)
        #expect(patch.title == "새 제목")
        #expect(patch.characters == nil)
        #expect(patch.startSettings == nil)
        #expect(patch.storySettings == nil)

        var resent = base
        resent.sendAll = true
        let all = resent.patch(restored.form)
        #expect(all.title == restored.form.title)
        #expect(all.startSettings?.first?.id == "ss1")
        #expect(all.characters?.map(\.id) == ["sc1", "sc2"])
    }

    @Test("검수 사유를 경로의 칸에 붙이고 칸을 모르면 탭과 함께 안내로 둔다")
    func reasons() throws {
        let restored = GeneralStoryRestore.restore(
            try GeneralReviewFixtures.content(GeneralCreateStoreTests.validForm),
            matchByPosition: true
        )
        let review = GeneralReview(
            submissionId: "s1",
            status: .rejected,
            issues: [
                .init(path: "title", reason: "제목 사유"),
                .init(path: "characters[1].description", reason: "소개 사유"),
                .init(path: "storySettings.userRoleSetting", reason: "주인공 사유"),
                .init(path: "unknown", reason: " "),
            ],
            imageErrors: [.init(path: "thumbnailObjectKey", errorCode: "IMAGE_INVALID")]
        )
        let reasons = GeneralReviewReasons(review, restored: restored)
        let second = restored.form.supporting[1].id
        #expect(reasons.fields[GeneralFieldTarget(.title)] == "제목 사유")
        #expect(reasons.fields[.character(.characterDescription, second)] == "소개 사유")
        #expect(reasons.fields[GeneralFieldTarget(.cover)] == CreateText.text("general_editor_image_invalid"))
        #expect(
            reasons.notes == [
                .init(tab: .protagonist, text: "주인공 사유"),
                .init(tab: nil, text: CreateText.text("general_editor_unknown_issue")),
            ]
        )
        #expect(reasons.first == GeneralFieldTarget(.title))

        var form = restored.form
        form.title = "고친 제목"
        let kept = reasons.keeping(unchangedFrom: restored.form, in: form)
        #expect(kept.fields[GeneralFieldTarget(.title)] == nil)
        #expect(kept.fields[.character(.characterDescription, second)] == "소개 사유")
    }
}

@MainActor
@Suite("검수 결과 대기 관찰")
struct GeneralReviewWatchTests {
    @Test("기다리는 동안과 같은 결과를 보여 준 뒤 2분 동안 알림을 숨긴다")
    func suppression() {
        let clock = ManualClock()
        let watch = GeneralReviewWatch(clock: clock)
        #expect(!watch.suppressesNotification(submissionId: "s1", status: "APPROVED"))
        watch.begin("s1")
        #expect(watch.suppressesNotification(submissionId: "s1", status: "APPROVED"))
        #expect(!watch.suppressesNotification(submissionId: "s2", status: "APPROVED"))
        watch.didShow("s1", status: "APPROVED")
        watch.end("s1")
        #expect(watch.suppressesNotification(submissionId: "s1", status: "APPROVED"))
        #expect(!watch.suppressesNotification(submissionId: "s1", status: "REJECTED"))
        clock.advance(by: GeneralReviewWatch.shownWindow)
        #expect(!watch.suppressesNotification(submissionId: "s1", status: "APPROVED"))
    }
}

@MainActor
@Suite("일반 제작 재제출, 수정과 검수 결과")
struct GeneralReviewStoreTests {
    private let drafts = FakeGeneralDrafts()
    private let stories = FakeGeneralStories()
    private let records = FakeGeneralRecords()
    private let catalog = FakeKeywordCatalog()
    private let chats = FakeGeneralChats()
    private let analytics = CreateAnalyticsLog()
    private let clock = ManualClock()
    private let watch: GeneralReviewWatch

    init() {
        watch = GeneralReviewWatch(clock: clock)
    }

    private func makeStore(
        _ entry: GeneralFormEntry
    ) -> (GeneralCreateStore, CreateCollectedEffects<GeneralCreateEffect>) {
        let store = GeneralCreateStore(
            entry: entry,
            drafts: drafts,
            stories: stories,
            records: records,
            catalog: catalog,
            chats: chats,
            watch: watch,
            analytics: analytics,
            clock: clock
        )
        return (store, CreateCollectedEffects(store.effects()))
    }

    /// 반려된 신규 제출본을 연 Store입니다.
    private func rejectedStore() async throws -> (GeneralCreateStore, CreateCollectedEffects<GeneralCreateEffect>) {
        stories.submissionResults = [
            .success(
                try GeneralReviewFixtures.submission(
                    .rejected,
                    issues: [.init(path: "title", reason: "제목 사유")]
                )
            )
        ]
        let (store, effects) = makeStore(.resubmission(submissionId: "s9"))
        store.send(.appeared)
        _ = await waitUntil { store.state.phase == .editing && store.state.genre.catalog != nil }
        return (store, effects)
    }

    /// 다음 조회 대기를 끝냅니다.
    private func tick() async {
        _ = await waitUntil { clock.pendingSleepCount > 0 }
        clock.advance(by: GeneralCreateStore.reviewInterval)
    }

    /// 수정 폼을 연 Store입니다.
    private func editStore(
        _ content: GeneralStoryContent? = nil
    ) async throws -> (GeneralCreateStore, CreateCollectedEffects<GeneralCreateEffect>) {
        let content = try content ?? GeneralReviewFixtures.serverContent()
        stories.editFormResults = [.success(GeneralEditForm(content: content, review: nil))]
        let (store, effects) = makeStore(.edit(storyId: "st1"))
        store.send(.appeared)
        _ = await waitUntil { store.state.phase == .editing && store.state.genre.catalog != nil }
        return (store, effects)
    }

    @Test("반려된 제출본은 안내와 칸 사유를 붙여 열고 첫 사유의 칸으로 옮긴다")
    func opensRejected() async throws {
        let (store, _) = try await rejectedStore()
        #expect(store.state.mode == .resubmission)
        #expect(store.state.reviewNotice?.kind == .rejected)
        #expect(store.state.errors[GeneralFieldTarget(.title)] == .review("제목 사유"))
        #expect(store.state.scrollRequest?.target == GeneralFieldTarget(.title))
        #expect(!store.state.canSaveDraft)
    }

    @Test("검토 중인 제출본은 열지 않고 알린 뒤 닫는다")
    func pendingSubmissionCloses() async throws {
        stories.submissionResults = [.success(try GeneralReviewFixtures.submission(.pending))]
        let (store, effects) = makeStore(.resubmission(submissionId: "s9"))
        store.send(.appeared)
        #expect(await waitUntil { effects.closes == 1 })
        #expect(await waitUntil { effects.toasts == [CreateText.text("general_editor_pending")] })
    }

    @Test("재제출이 접수되면 보이는 동안 조회하고 승인되면 채팅을 만들어 상세와 채팅을 연다")
    func resubmitApproved() async throws {
        let (store, effects) = try await rejectedStore()
        store.send(.submit)
        #expect(await waitUntil { store.state.submission == .reviewing(submissionId: "s9") })
        #expect(stories.resubmitted.map(\.id) == ["s9"])
        #expect(stories.resubmitted.first?.request.draftId == nil)
        #expect(store.state.reviewNotice == nil)
        #expect(records.submissionChanges == 1)
        #expect(await waitUntil { effects.toasts == [CreateText.text("general_editor_reviewing")] })

        stories.submissionResults = [.success(try GeneralReviewFixtures.submission(.pending))]
        stories.submissionFallback = .success(try GeneralReviewFixtures.submission(.approved, storyId: "st1"))
        store.send(.visibilityChanged(isVisible: true, isForeground: true))
        #expect(await waitUntil { watch.suppressesNotification(submissionId: "s9", status: "APPROVED") })
        await tick()
        await tick()
        #expect(await waitUntil { effects.openedStory?.storyId == "st1" })
        #expect(effects.openedStory?.chatId == "c1")
        #expect(chats.storyIds == ["st1"])
        #expect(records.submissionChanges == 2)
        #expect(watch.suppressesNotification(submissionId: "s9", status: "APPROVED"))
    }

    @Test("화면이 숨으면 조회를 멈추고 상한은 접수 시점부터 잰다")
    func pollingPausesAndTimesOut() async throws {
        let (store, effects) = try await rejectedStore()
        stories.submissionFallback = .success(try GeneralReviewFixtures.submission(.pending))
        store.send(.submit)
        #expect(await waitUntil { store.state.submission == .reviewing(submissionId: "s9") })
        let loaded = stories.submissionCalls
        try? await Task.sleep(for: .milliseconds(50))
        #expect(clock.pendingSleepCount == 0)

        store.send(.visibilityChanged(isVisible: true, isForeground: true))
        await tick()
        #expect(await waitUntil { stories.submissionCalls == loaded + 1 })
        store.send(.visibilityChanged(isVisible: true, isForeground: false))
        #expect(await waitUntil { clock.pendingSleepCount == 0 })
        #expect(!watch.suppressesNotification(submissionId: "s9", status: "APPROVED"))

        clock.advance(by: GeneralCreateStore.reviewLimit)
        store.send(.visibilityChanged(isVisible: true, isForeground: true))
        #expect(await waitUntil { effects.closes == 1 })
        #expect(effects.toasts.last == CreateText.text("general_editor_timeout_create"))
        #expect(stories.submissionCalls == loaded + 1)
    }

    @Test("조회 중 반려되면 입력을 다시 열고 새 사유를 붙인다")
    func pollingRejected() async throws {
        let (store, effects) = try await rejectedStore()
        store.send(.edit(GeneralFieldTarget(.title), "고친 제목"))
        store.send(.submit)
        #expect(await waitUntil { store.state.submission == .reviewing(submissionId: "s9") })
        stories.submissionFallback = .success(
            try GeneralReviewFixtures.submission(.failed, issues: [.init(path: "oneLineIntro", reason: "소개 사유")])
        )
        store.send(.visibilityChanged(isVisible: true, isForeground: true))
        await tick()
        #expect(await waitUntil { store.state.submission == .idle })
        #expect(store.state.reviewNotice?.kind == .failed)
        #expect(store.state.errors[GeneralFieldTarget(.intro)] == .review("소개 사유"))
        #expect(store.state.isEditable)
        #expect(await waitUntil { effects.toasts.last == CreateText.text("general_editor_rejected_toast") })
    }

    @Test("신규 등록이 화면에서 반려되면 다음 등록은 같은 제출본을 다시 보내고 임시 저장을 막는다")
    func createRejectedResubmits() async throws {
        drafts.detail = .success(
            GeneralDraftDetail(
                version: 3,
                payload: GeneralDraftPayload(
                    json: GeneralDraftPayload.json(GeneralCreateStoreTests.validForm),
                    imageURLs: [:]
                )
            )
        )
        let (store, _) = makeStore(.create(draftId: "d1", resume: true))
        store.send(.appeared)
        _ = await waitUntil { store.state.phase == .editing && store.state.genre.catalog != nil }
        store.send(.visibilityChanged(isVisible: true, isForeground: true))
        store.send(.submit)
        #expect(await waitUntil { store.state.submission == .reviewing(submissionId: "s1") })
        stories.submissionFallback = .success(
            try GeneralReviewFixtures.submission(.rejected, id: "s1", issues: [.init(path: "title", reason: "제목 사유")])
        )
        await tick()
        #expect(await waitUntil { store.state.submission == .idle })
        #expect(store.state.mode == .resubmission)
        store.send(.edit(GeneralFieldTarget(.title), "고친 제목"))
        #expect(await waitUntil { store.state.form.title == "고친 제목" })
        #expect(!store.state.canSaveDraft)
        store.send(.submit)
        #expect(await waitUntil { store.state.submission == .reviewing(submissionId: "s1") })
        #expect(stories.registered.count == 1)
        #expect(stories.resubmitted.map(\.id) == ["s1"])
        #expect(stories.resubmitted.first?.request.draftId == nil)
        #expect(records.accepted == ["d1"])
    }

    @Test("검토 중에 닫으면 조회와 알림 숨김을 끝낸다")
    func closeEndsWatch() async throws {
        let (store, effects) = try await rejectedStore()
        stories.submissionFallback = .success(try GeneralReviewFixtures.submission(.pending))
        store.send(.visibilityChanged(isVisible: true, isForeground: true))
        store.send(.submit)
        #expect(await waitUntil { watch.suppressesNotification(submissionId: "s9", status: "APPROVED") })
        store.send(.close)
        #expect(await waitUntil { store.state.exitPrompt == .submitted })
        #expect(effects.closes == 0)
        store.send(.confirmClose)
        #expect(await waitUntil { effects.closes == 1 })
        #expect(!watch.suppressesNotification(submissionId: "s9", status: "APPROVED"))
        #expect(await waitUntil { clock.pendingSleepCount == 0 })
    }

    @Test("조회를 기다리는 사이 회원이 바뀌면 결과를 보이지 않고 잠근다")
    func memberChangedDuringReview() async throws {
        let (store, effects) = try await rejectedStore()
        store.send(.visibilityChanged(isVisible: true, isForeground: true))
        store.send(.submit)
        #expect(await waitUntil { store.state.submission == .reviewing(submissionId: "s9") })
        stories.submissionFallback = .success(try GeneralReviewFixtures.submission(.approved, storyId: "st1"))
        records.memberId = "b"
        await tick()
        #expect(await waitUntil { store.state.submission == .uncertain })
        #expect(effects.openedStory == nil)
        #expect(chats.storyIds.isEmpty)
    }

    @Test("수정은 바뀐 필드만 보내고 바로 반영되면 알리고 닫는다")
    func editUpdated() async throws {
        let (store, effects) = try await editStore()
        #expect(store.state.mode == .edit)
        store.send(.edit(GeneralFieldTarget(.title), "새 제목"))
        store.send(.submit)
        #expect(await waitUntil { effects.closes == 1 })
        #expect(stories.patches.map(\.title) == ["새 제목"])
        #expect(stories.patches.first?.characters == nil)
        #expect(effects.toasts == [CreateText.text("general_editor_updated")])
        #expect(records.submissionChanges == 1)
        #expect(analytics.names == ["client_storyEdit_viewed", "client_storyEdit_completed"])
    }

    @Test("바꾼 것이 없으면 보내지 않고 닫는다")
    func editUnchanged() async throws {
        let (store, effects) = try await editStore()
        store.send(.submit)
        #expect(await waitUntil { effects.closes == 1 })
        #expect(stories.patches.isEmpty)
    }

    @Test("검수에 접수된 수정이 승인되면 알리고 닫는다")
    func editAcceptedApproved() async throws {
        stories.updateResult = .success(.accepted(submissionId: "e1"))
        let (store, effects) = try await editStore()
        store.send(.edit(GeneralFieldTarget(.title), "새 제목"))
        store.send(.visibilityChanged(isVisible: true, isForeground: true))
        store.send(.submit)
        #expect(await waitUntil { store.state.submission == .reviewing(submissionId: "e1") })
        #expect(store.state.isEditUnderReview)
        #expect(store.state.canChangeTab)
        stories.submissionFallback = .success(try GeneralReviewFixtures.submission(.approved, id: "e1", storyId: "st1"))
        await tick()
        #expect(await waitUntil { effects.closes == 1 })
        #expect(effects.toasts.last == CreateText.text("general_editor_updated"))
        #expect(effects.openedStory == nil)
        #expect(chats.storyIds.isEmpty)
    }

    @Test("이미 검토 중인 수정이 있으면 폼을 다시 읽어 잠근다")
    func editConflict() async throws {
        stories.updateResult = .failure(.server(status: 409, code: nil, requestId: nil))
        let content = try GeneralReviewFixtures.serverContent()
        let (store, effects) = try await editStore(content)
        let pending = try #require(GeneralReview(submissionId: "p1", status: "PENDING", issues: [], imageErrors: []))
        stories.editFormResults = [.success(GeneralEditForm(content: content, review: pending))]
        store.send(.edit(GeneralFieldTarget(.title), "새 제목"))
        store.send(.submit)
        #expect(await waitUntil { store.state.submission == .reviewing(submissionId: "p1") })
        #expect(await waitUntil { effects.toasts == [CreateText.text("general_editor_pending")] })
        #expect(!store.state.isEditable)
        #expect(effects.closes == 0)
    }

    @Test("수정 화면은 바꾼 것이 없으면 확인 없이 닫고 바꾸면 사라진다고 확인한다. 진입과 저장 접수를 기록한다")
    func editExitAndAnalytics() async throws {
        let (store, effects) = try await editStore()
        #expect(analytics.events == [AnalyticsEvent("client_storyEdit_viewed", ["story_id": .string("st1")])])
        #expect(store.state.exitWarning == nil)
        store.send(.edit(GeneralFieldTarget(.title), "새 제목"))
        store.send(.close)
        #expect(await waitUntil { store.state.exitPrompt == .unsavedEdit })
        var uncertain = store.state
        uncertain.submission = .uncertain
        #expect(uncertain.exitWarning == .unsavedEdit)
        store.send(.dismissClose)
        store.send(.submit)
        #expect(await waitUntil { effects.closes == 1 })
        #expect(analytics.events.last == AnalyticsEvent("client_storyEdit_completed", ["story_id": .string("st1")]))
        #expect(!analytics.names.contains("client_generalCreate_reviewResult_shown"))
    }

    @Test("검수에 접수된 수정은 검토 중에 확인 없이 닫는다")
    func editUnderReviewClosesWithoutPrompt() async throws {
        stories.updateResult = .success(.accepted(submissionId: "e1"))
        let (store, effects) = try await editStore()
        store.send(.edit(GeneralFieldTarget(.title), "새 제목"))
        store.send(.submit)
        #expect(await waitUntil { store.state.submission == .reviewing(submissionId: "e1") })
        #expect(analytics.names.last == "client_storyEdit_completed")
        store.send(.close)
        #expect(await waitUntil { effects.closes == 1 })
        #expect(store.state.exitPrompt == nil)
    }

    @Test("반려된 제출본은 고치면 접수 뒤 고친 내용이 사라진다고 확인하고, 검수 결과를 결과와 함께 기록한다")
    func resubmissionExitAndReviewResult() async throws {
        let (store, _) = try await rejectedStore()
        #expect(store.state.exitWarning == .submitted)
        store.send(.edit(GeneralFieldTarget(.title), "고친 제목"))
        #expect(await waitUntil { store.state.exitWarning == .editedSubmission })

        stories.submissionFallback = .success(
            try GeneralReviewFixtures.submission(.rejected, issues: [.init(path: "title", reason: "제목 사유")])
        )
        store.send(.visibilityChanged(isVisible: true, isForeground: true))
        store.send(.submit)
        #expect(await waitUntil { store.state.submission == .reviewing(submissionId: "s9") })
        #expect(store.state.exitWarning == .submitted)
        await tick()
        #expect(await waitUntil { store.state.submission == .idle })
        #expect(
            analytics.events.last
                == AnalyticsEvent(
                    "client_generalCreate_reviewResult_shown",
                    ["submission_id": .string("s9"), "result": .string("rejected")]
                )
        )
    }

    @Test("화면 대기 상한을 넘기면 검수 결과를 timeout으로 기록한다")
    func reviewTimeoutIsTracked() async throws {
        let (store, effects) = try await rejectedStore()
        stories.submissionFallback = .success(try GeneralReviewFixtures.submission(.pending))
        store.send(.submit)
        #expect(await waitUntil { store.state.submission == .reviewing(submissionId: "s9") })
        clock.advance(by: GeneralCreateStore.reviewLimit)
        store.send(.visibilityChanged(isVisible: true, isForeground: true))
        #expect(await waitUntil { effects.closes == 1 })
        #expect(
            analytics.events.last
                == AnalyticsEvent(
                    "client_generalCreate_reviewResult_shown",
                    ["submission_id": .string("s9"), "result": .string("timeout")]
                )
        )
    }

    @Test("표지를 지우면 수정 본문보다 먼저 따로 지운다")
    func editDeletesCover() async throws {
        var content = try GeneralReviewFixtures.serverContent()
        content.thumbnailObjectKey = "covers/a.jpg"
        content.thumbnailUrl = "https://example.com/a.jpg"
        let (store, effects) = try await editStore(content)
        #expect(store.state.form.cover != nil)
        store.send(.removeImage(.cover))
        store.send(.edit(GeneralFieldTarget(.title), "새 제목"))
        store.send(.submit)
        #expect(await waitUntil { effects.closes == 1 })
        #expect(stories.calls == ["deleteCover", "update"])
        #expect(stories.patches.first?.thumbnailObjectKey == nil)
    }
}

enum GeneralReviewFixtures {
    /// 폼으로 만든 등록 본문을 서버 입력으로 읽은 값입니다.
    static func content(_ form: GeneralStoryForm) throws -> GeneralStoryContent {
        let data = try JSONEncoder().encode(GeneralStoryRequest(form: form, draftId: nil))
        return try JSONDecoder().decode(GeneralStoryContent.self, from: data)
    }

    /// 서버 ID가 붙은 기존 스토리 입력입니다.
    @MainActor
    static func serverContent() throws -> GeneralStoryContent {
        var content = try content(GeneralCreateStoreTests.validForm)
        content.startSettings[0].id = "ss1"
        content.characters[0].id = "sc1"
        content.characters[1].id = "sc2"
        return content
    }

    @MainActor
    static func submission(
        _ status: GeneralReview.Status,
        id: String = "s9",
        storyId: String? = nil,
        issues: [GeneralReview.Issue] = []
    ) throws -> GeneralSubmission {
        GeneralSubmission(
            review: GeneralReview(submissionId: id, status: status, issues: issues),
            storyId: storyId,
            content: try content(GeneralCreateStoreTests.validForm)
        )
    }
}

extension CreateCollectedEffects where Effect == GeneralCreateEffect {
    var closes: Int {
        received.count(where: { if case .close = $0 { true } else { false } })
    }

    var openedStory: (storyId: String, chatId: String?)? {
        received.lazy.compactMap { effect -> (String, String?)? in
            if case .openStory(let storyId, let chatId) = effect { (storyId, chatId) } else { nil }
        }
        .first
    }
}
