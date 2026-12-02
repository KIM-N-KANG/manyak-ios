import Foundation
import ManyakAnalytics
import ManyakTesting
import Testing

@testable import ManyakCommon
@testable import ManyakStudio

@MainActor
@Suite("제작 탭 카드 옵션")
struct StudioCardOptionsTests {
    private let analytics = AnalyticsLog()
    private let lists = FakeStudioLists()
    private let progress = FakeProgress()
    private let deletion = FakeStoryDeletion()
    private let clock = ManualClock()

    private func makeStore() -> (StudioStore, CollectedEffects<StudioEffect>) {
        let store = StudioStore(
            lists: lists,
            progress: progress,
            options: studioOptions(deletion: deletion),
            analytics: analytics,
            clock: clock
        )
        return (store, CollectedEffects(store.effects()))
    }

    private func loadedStore() async -> (StudioStore, CollectedEffects<StudioEffect>) {
        let (store, effects) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { !store.state.isListLoading && store.state.storiesLoaded })
        return (store, effects)
    }

    private func events(_ name: String) -> [AnalyticsEvent] {
        analytics.events.filter { $0.name == name }
    }

    @Test("내 스토리 더보기는 옵션 열림을 기록하고 수정하기, 신고하기, 삭제하기 순으로 보인다")
    func storyOptions() async {
        lists.stories = .success([story("s1")])
        let (store, _) = await loadedStore()
        let card = StudioCard.story(story("s1"))
        store.send(.card(.openOptions(card)))
        #expect(await waitUntil { store.state.optionsTarget == card })
        #expect(events("client_storyList_storyOptions_opened").map(\.properties) == [["story_id": .string("s1")]])
        #expect(card.options == [.edit, .report, .delete])
        #expect(card.label(for: .delete) == StudioText.delete)
    }

    @Test("만들던 스토리와 제출본의 옵션 열기는 스토리 옵션 열림을 기록하지 않는다")
    func progressOptionsNotTracked() async {
        progress.drafts = [draft("d1", stage: .keyword)]
        let (store, _) = await loadedStore()
        let card = StudioCard.draft(draft("d1", stage: .keyword))
        store.send(.card(.openOptions(card)))
        #expect(await waitUntil { store.state.optionsTarget == card })
        #expect(events("client_storyList_storyOptions_opened").isEmpty)
        #expect(card.options == [.delete])
    }

    @Test("내 스토리 삭제가 성공하면 그 카드만 빼고 알린 뒤 삭제를 기록하고 목록을 다시 읽는다")
    func deleteStory() async {
        lists.stories = .success([story("s1"), story("s2")])
        let (store, effects) = await loadedStore()
        let card = StudioCard.story(story("s1"))
        store.send(.card(.choose(card, .delete)))
        #expect(await waitUntil { store.state.pendingDelete == card })
        store.send(.card(.confirmDelete(card)))
        #expect(await waitUntil { store.state.deletingCardId == card.id && deletion.calls.waitingCount == 1 })
        #expect(store.state.pendingDelete == nil)
        let storyCalls = lists.storyCalls
        lists.stories = .success([story("s2")])
        deletion.calls.resolve(.success(()))
        #expect(await waitUntil { effects.received.contains(.showMessage(.storyDeleted)) })
        await store.awaitDispatchedEvents()
        #expect(store.state.stories.map(\.id) == ["s2"])
        #expect(store.state.deletingCardId == nil)
        #expect(events("client_storyList_story_deleted").map(\.properties) == [["story_id": .string("s1")]])
        #expect(await waitUntil { lists.storyCalls == storyCalls + 1 })
    }

    @Test("내 스토리 삭제가 실패하면 카드를 두고 실패를 알리며 삭제를 기록하지 않는다")
    func deleteStoryFailure() async {
        lists.stories = .success([story("s1")])
        let (store, effects) = await loadedStore()
        let card = StudioCard.story(story("s1"))
        store.send(.card(.confirmDelete(card)))
        #expect(await waitUntil { deletion.calls.waitingCount == 1 })
        deletion.calls.resolve(.failure(.network))
        #expect(await waitUntil { effects.received.contains(.showMessage(.deleteFailed)) })
        await store.awaitDispatchedEvents()
        #expect(store.state.stories.map(\.id) == ["s1"])
        #expect(store.state.deletingCardId == nil)
        #expect(events("client_storyList_story_deleted").isEmpty)
    }

    @Test("한 카드를 지우는 동안 다른 카드의 삭제 확인은 열리지 않는다")
    func oneDeletionAtATime() async {
        lists.stories = .success([story("s1"), story("s2")])
        let (store, _) = await loadedStore()
        store.send(.card(.confirmDelete(.story(story("s1")))))
        #expect(await waitUntil { store.state.deletingCardId != nil })
        store.send(.card(.choose(.story(story("s2")), .delete)))
        store.send(.card(.confirmDelete(.story(story("s2")))))
        await store.awaitDispatchedEvents()
        #expect(store.state.pendingDelete == nil)
        #expect(deletion.calls.callCount == 1)
    }

    @Test("검토 중 제출본은 고를 때 취소를 기록하고 성공하면 카드를 빼고 등록 취소를 알린다")
    func cancelPendingSubmission() async {
        lists.submissions = .success([submission("sub1", .pending)])
        let (store, effects) = await loadedStore()
        let card = StudioCard.submission(submission("sub1", .pending))
        #expect(card.label(for: .delete) == StudioText.submissionCancel)
        store.send(.card(.choose(card, .delete)))
        #expect(await waitUntil { store.state.pendingDelete == card })
        #expect(
            events("client_storyList_submissionCard_clicked").map(\.properties) == [
                ["submission_id": .string("sub1"), "status": .string("pending"), "action": .string("cancel")]
            ]
        )
        store.send(.card(.confirmDelete(card)))
        #expect(await waitUntil { lists.deletions.waitingCount == 1 })
        let storyCalls = lists.storyCalls
        let submissionCalls = lists.submissionCalls
        lists.submissions = .success([])
        lists.deletions.resolve(.success(()))
        #expect(await waitUntil { effects.received.contains(.showMessage(.submissionCanceled)) })
        #expect(await waitUntil { lists.submissionCalls == submissionCalls + 1 && lists.storyCalls == storyCalls + 1 })
        await store.awaitDispatchedEvents()
        #expect(store.state.submissions.isEmpty)
    }

    @Test("반려 제출본 삭제가 실패하면 삭제를 기록한 채 카드를 두고 알린 뒤 서버 목록으로 맞춘다")
    func deleteRejectedSubmissionFailure() async {
        lists.submissions = .success([submission("sub1", .rejected)])
        let (store, effects) = await loadedStore()
        let card = StudioCard.submission(submission("sub1", .rejected))
        store.send(.card(.choose(card, .delete)))
        #expect(await waitUntil { store.state.pendingDelete == card })
        #expect(events("client_storyList_submissionCard_clicked").first?.properties["action"] == .string("delete"))
        store.send(.card(.confirmDelete(card)))
        #expect(await waitUntil { lists.deletions.waitingCount == 1 })
        let submissionCalls = lists.submissionCalls
        lists.deletions.resolve(.failure(.server(status: 409, code: nil, requestId: nil)))
        #expect(await waitUntil { effects.received.contains(.showMessage(.deleteFailed)) })
        #expect(await waitUntil { lists.submissionCalls == submissionCalls + 1 })
        await store.awaitDispatchedEvents()
        #expect(store.state.submissions.map(\.id) == ["sub1"])
        #expect(store.state.deletingCardId == nil)
    }

    @Test("제출본을 지우는 동안에는 목록을 새로 읽지 않고, 삭제 전에 시작한 늦은 목록이 카드를 되살리지 않는다")
    func submissionDeletionSerialized() async {
        lists.submissions = .success([submission("sub1", .rejected)])
        let (store, _) = await loadedStore()
        lists.holdsSubmissions = true
        store.send(.refreshRequested)
        #expect(await waitUntil { lists.heldSubmissions.waitingCount == 1 })

        let card = StudioCard.submission(submission("sub1", .rejected))
        store.send(.card(.confirmDelete(card)))
        #expect(await waitUntil { lists.deletions.waitingCount == 1 })
        let callsDuringDelete = lists.submissionCalls
        progress.send(.submissionChanged)
        store.send(.pullToRefresh)
        // 삭제 전 조회는 버렸으므로 그 응답이 와도 반영하지 않습니다.
        lists.heldSubmissions.resolve(.success([submission("sub1", .rejected)]))
        lists.deletions.resolve(.success(()))
        #expect(await waitUntil { lists.heldSubmissions.waitingCount == 1 })
        #expect(lists.submissionCalls == callsDuringDelete + 1)
        await store.awaitDispatchedEvents()
        #expect(store.state.submissions.isEmpty)
        lists.heldSubmissions.resolve(.success([]))
        #expect(await waitUntil { store.runningTaskCount <= 2 })
        #expect(store.state.submissions.isEmpty)
    }

    @Test("직전 목록에 있던 제출본이 빠지면 내 스토리를 다시 읽는다")
    func vanishedSubmissionReloadsStories() async {
        lists.submissions = .success([submission("sub1", .pending)])
        let (store, _) = await loadedStore()
        #expect(await waitUntil { clock.pendingSleepCount == 1 })
        let storyCalls = lists.storyCalls
        lists.submissions = .success([])
        clock.advance(by: .seconds(5))
        #expect(await waitUntil { store.state.submissions.isEmpty })
        #expect(await waitUntil { lists.storyCalls == storyCalls + 1 })
    }

    @Test("만들던 스토리를 지우면 그 카드를 빼고, 실패하면 카드를 두고 알린다")
    func discardDraft() async {
        progress.drafts = [draft("d1", stage: .keyword), draft("d2", stage: .storyline)]
        let (store, effects) = await loadedStore()
        store.send(.card(.confirmDelete(.draft(draft("d1", stage: .keyword)))))
        #expect(await waitUntil { store.state.drafts.map(\.draftId) == ["d2"] && store.state.deletingCardId == nil })
        #expect(progress.discarded == ["d1"])

        progress.discardSucceeds = false
        store.send(.card(.confirmDelete(.draft(draft("d2", stage: .storyline)))))
        #expect(await waitUntil { effects.received.contains(.showMessage(.deleteFailed)) })
        await store.awaitDispatchedEvents()
        #expect(store.state.drafts.map(\.draftId) == ["d2"])
        #expect(!effects.received.contains(.showMessage(.storyDeleted)))
    }

    @Test("열린 옵션 시트는 목록을 따라 같은 카드의 새 상태로 바뀌고 목록에서 빠지면 닫힌다")
    func optionsFollowList() async {
        lists.submissions = .success([submission("sub1", .pending)])
        let (store, _) = await loadedStore()
        store.send(.card(.openOptions(.submission(submission("sub1", .pending)))))
        #expect(await waitUntil { store.state.optionsTarget != nil })

        lists.submissions = .success([submission("sub1", .rejected)])
        progress.send(.submissionChanged)
        #expect(await waitUntil { store.state.optionsTarget == .submission(submission("sub1", .rejected)) })

        lists.submissions = .success([])
        progress.send(.submissionChanged)
        #expect(await waitUntil { store.state.optionsTarget == nil })
    }

    @Test("수정하기는 내 스토리면 수정 화면, 제출본이면 기록하고 재제출 화면을 연다")
    func edit() async {
        let (store, effects) = makeStore()
        store.send(.card(.choose(.story(story("s1")), .edit)))
        store.send(.card(.choose(.submission(submission("sub1", .failed)), .edit)))
        // 검토 중 제출본에는 수정하기가 없습니다.
        store.send(.card(.choose(.submission(submission("sub2", .pending)), .edit)))
        #expect(
            await waitUntil {
                effects.received == [.editStory(storyId: "s1"), .openSubmission(submissionId: "sub1")]
            }
        )
        await store.awaitDispatchedEvents()
        #expect(events("client_storyList_submissionCard_clicked").map { $0.properties["action"] } == [.string("edit")])
    }

    @Test("신고하기는 내 스토리의 신고 시트를 연다")
    func report() async {
        let (store, _) = makeStore()
        store.send(.card(.choose(.story(story("s1")), .report)))
        #expect(await waitUntil { store.state.report.isPresented })
        #expect(store.state.report.form?.storyId == "s1")
    }

    @Test("옵션 시트, 삭제 확인, 신고 시트가 떠 있는 동안에는 첫 진입 안내의 완성 중 단계를 받지 않는다")
    func tutorialWaitsForOverlays() async {
        progress.completions = [
            CompletionRequestSummary(requestId: "r1", status: .completing, submittedAt: .now, createdAt: nil)
        ]
        lists.stories = .success([story("s1")])
        let (store, _) = await loadedStore()
        let card = StudioCard.story(story("s1"))
        #expect(await waitUntil { store.state.tutorialScreen == .completing })

        store.send(.card(.openOptions(card)))
        #expect(await waitUntil { store.state.tutorialScreen == nil })
        // 시트가 다 닫힌 뒤 고른 항목과 닫기가 이 순서로 옵니다. 그 사이에 조건이 다시 생기지 않습니다.
        store.send(.card(.choose(card, .delete)))
        store.send(.card(.closeOptions))
        #expect(await waitUntil { store.state.optionsTarget == nil && store.state.pendingDelete == card })
        #expect(store.state.tutorialScreen == nil)
        store.send(.card(.cancelDelete))
        #expect(await waitUntil { store.state.tutorialScreen == .completing })

        store.send(.card(.choose(card, .report)))
        #expect(await waitUntil { store.state.report.isPresented })
        #expect(store.state.tutorialScreen == nil)
        store.send(.card(.report(.close)))
        #expect(await waitUntil { store.state.tutorialScreen == .completing })
    }

    @Test("내 스토리 카드 노출은 제작 구역과 위치로 기록하고 30초 안에는 다시 세지 않는다")
    func storyImpressions() async {
        let (store, _) = makeStore()
        store.send(.storyShown(storyId: "s1", position: 2))
        store.send(.storyShown(storyId: "s1", position: 2))
        await store.awaitDispatchedEvents()
        #expect(
            events("client_storyList_storyCard_impressed").map(\.properties) == [
                ["story_id": .string("s1"), "position": .int(2), "section": .string("created")]
            ]
        )
        clock.advance(by: .seconds(31))
        store.send(.storyShown(storyId: "s1", position: 2))
        #expect(await waitUntil { events("client_storyList_storyCard_impressed").count == 2 })
    }
}
