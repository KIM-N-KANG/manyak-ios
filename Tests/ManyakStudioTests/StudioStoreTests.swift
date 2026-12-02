import Foundation
import ManyakTesting
import Testing

@testable import ManyakCommon
@testable import ManyakStudio

@MainActor
@Suite("제작 탭 Store")
struct StudioStoreTests {
    private let analytics = AnalyticsLog()
    private let lists = FakeStudioLists()
    private let progress = FakeProgress()
    private let clock = ManualClock()

    private func makeStore() -> (StudioStore, CollectedEffects<StudioEffect>) {
        let store = StudioStore(lists: lists, progress: progress, analytics: analytics, clock: clock)
        return (store, CollectedEffects(store.effects()))
    }

    @Test("처음 보이면 초안, 완성 요청, 제출본과 내 스토리를 함께 읽고 진입을 한 번 기록한다")
    func loadsEverything() async {
        progress.drafts = [draft("d1", stage: .keyword)]
        lists.submissions = .success([submission("sub1", .rejected)])
        lists.stories = .success([story("s1")])
        let (store, _) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { store.state.content == .list && !store.state.isListLoading })
        #expect(store.state.progressCount == 2)
        #expect(store.state.storyCount == 1)
        #expect(store.state.showsCreateButton)
        #expect(progress.refreshDraftCalls == 1)
        #expect(analytics.names.filter { $0 == "client_storyList_viewed" }.count == 1)
        #expect(await waitUntil { analytics.names.contains("client_storyCreate_continueBanner_shown") })
    }

    @Test("진행 카드도 스토리도 없으면 빈 상태이고 제작 버튼은 보인다")
    func emptyState() async {
        let (store, _) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { store.state.content == .empty })
        #expect(store.state.showsCreateButton)
    }

    @Test("내 스토리 첫 조회가 실패하면 진행 카드가 없을 때 실패 화면이고 제작 버튼을 숨긴다")
    func failureWithoutProgress() async {
        lists.stories = .failure(.network)
        let (store, _) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { store.state.content == .failed })
        #expect(!store.state.showsCreateButton)
        #expect(analytics.names.contains("client_storyList_loadError_shown"))

        lists.stories = .success([story("s1")])
        store.send(.retry)
        #expect(await waitUntil { store.state.content == .list && store.state.stories.count == 1 })
    }

    @Test("기기 진행이 있으면 서버 목록이 실패해도 목록과 제작 버튼을 둔다")
    func failureWithProgress() async {
        progress.drafts = [draft("d1", stage: .storyline)]
        lists.stories = .failure(.network)
        let (store, _) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { store.state.loadFailed && store.state.draftsReady })
        #expect(store.state.content == .list)
        #expect(store.state.showsCreateButton)
    }

    @Test("제출본 조회 실패는 제출 카드만 숨기고 내 스토리는 보인다")
    func submissionFailure() async {
        lists.submissions = .failure(.network)
        lists.stories = .success([story("s1")])
        let (store, _) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { !store.state.isListLoading && store.state.storiesLoaded })
        #expect(store.state.submissions.isEmpty)
        #expect(store.state.content == .list)
    }

    @Test("만들던 스토리가 5개 이상이면 새 제작을 막고, 아니면 방식 선택으로 간다")
    func draftLimit() async {
        progress.drafts = (1...5).map { draft("d\($0)", stage: .keyword) }
        let (store, effects) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { store.state.drafts.count == 5 })
        store.send(.createTapped)
        #expect(await waitUntil { effects.received == [.showMessage(.draftLimit)] })

        progress.drafts = Array(progress.drafts.prefix(4))
        store.send(.refreshRequested)
        #expect(await waitUntil { store.state.drafts.count == 4 })
        store.send(.createTapped)
        #expect(await waitUntil { effects.received.last == .openCreate })
        #expect(analytics.names.filter { $0 == "client_storyList_createButton_clicked" }.count == 2)
    }

    @Test("완성된 스토리가 내 스토리에 실리면 요청 카드를 지운다")
    func reconcilesCompletedRequest() async {
        progress.completions = [completed("r1", storyId: "s1")]
        lists.stories = .success([story("s1")])
        let (store, _) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { progress.deletedRequests == ["r1"] })
    }

    @Test("완성된 스토리가 아직 목록에 없으면 요청마다 한 번만 목록을 다시 읽는다")
    func reloadsStoriesOnceForCompletedRequest() async {
        progress.completions = [completed("r1", storyId: "s9")]
        lists.stories = .success([story("s1")])
        let (store, _) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { lists.storyCalls == 2 && store.runningTaskCount <= 2 })
        #expect(progress.deletedRequests.isEmpty)
        #expect(lists.storyCalls == 2)
    }

    @Test("당겨서 새로고침이 실패하면 보던 목록을 두고 알린다")
    func refreshFailure() async {
        lists.stories = .success([story("s1")])
        let (store, effects) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { store.state.stories.count == 1 })
        lists.stories = .failure(.network)
        store.send(.pullToRefresh)
        #expect(await waitUntil { effects.received.contains(.showMessage(.refreshFailed)) })
        // Effect는 앞서 보낸 Event가 state에 반영되기 전에 닿을 수 있습니다.
        await store.awaitDispatchedEvents()
        #expect(store.state.stories.count == 1)
        #expect(store.state.content == .list)
    }

    @Test("완성 실패 신호를 받으면 알리고 카드를 다시 읽는다")
    func completionFailureMessage() async {
        let (store, effects) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { store.state.content == .empty })
        progress.drafts = [draft("d1", stage: .additionalInfo)]
        progress.send(.completionFailed(.contentRejected))
        #expect(await waitUntil { effects.received.contains(.showMessage(.completionFailed(.contentRejected))) })
        #expect(await waitUntil { store.state.drafts.count == 1 })
    }

    @Test("완성 중 카드가 보이는 동안 5초마다 완성 요청을 확인하고 숨기면 멈춘다")
    func pollsWhileCompleting() async {
        progress.completions = [
            CompletionRequestSummary(requestId: "r1", status: .completing, submittedAt: .now, createdAt: nil)
        ]
        let (store, _) = makeStore()
        store.send(.appeared)
        // 첫 확인 작업이 끝나고 카드가 반영될 때까지 기다립니다. 주기가 그보다 먼저 오면 진행 중인 확인과 겹친다고 보고
        // 새 확인을 시작하지 않습니다. 남는 작업은 변화 관찰과 주기 조회 둘입니다.
        #expect(
            await waitUntil {
                progress.refreshCompletionCalls == 1 && clock.pendingSleepCount == 1 && store.runningTaskCount == 2
                    && store.state.completions.count == 1
            }
        )
        clock.advance(by: .seconds(5))
        #expect(await waitUntil { progress.refreshCompletionCalls == 2 })

        store.send(.disappeared)
        #expect(await waitUntil { clock.pendingSleepCount == 0 && store.runningTaskCount == 1 })
        clock.advance(by: .seconds(5))
        #expect(progress.refreshCompletionCalls == 2)
    }

    @Test("이어서 만들기는 기록하고 그 카드를 연다")
    func resume() async {
        let (store, effects) = makeStore()
        let card = draft("d1", stage: .general)
        store.send(.resumeTapped(card))
        #expect(await waitUntil { effects.received == [.resume(card)] })
        #expect(analytics.names == ["client_storyCreate_continueBanner_clicked"])
    }

    @Test("첫 조회 중 조용한 다시 읽기가 끼어들어 실패해도 골격에 머물지 않고 실패 화면이다")
    func silentReloadDuringBlockingFailure() async {
        lists.stories = .failure(.network)
        let (store, _) = makeStore()
        store.send(.appeared)
        store.send(.refreshRequested)
        #expect(await waitUntil { store.state.content == .failed })
        #expect(!store.state.isLoading)
    }

    @Test("완성 요청을 지우지 못하면 다음 정리에서 다시 지운다")
    func retriesFailedDeletion() async {
        progress.completions = [completed("r1", storyId: "s1")]
        progress.deleteFails = true
        lists.stories = .success([story("s1")])
        let (store, _) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { !progress.deletedRequests.isEmpty })
        #expect(!progress.completions.isEmpty)
        progress.deleteFails = false
        store.send(.refreshRequested)
        #expect(await waitUntil { progress.completions.isEmpty })
        #expect(progress.deletedRequests.allSatisfy { $0 == "r1" })
    }

    @Test("회원 프로필이 도착하면 카드를 다시 읽는다")
    func memberChangedReloads() async {
        let (store, _) = makeStore()
        store.send(.appeared)
        #expect(await waitUntil { store.state.content == .empty })
        progress.drafts = [draft("d1", stage: .keyword)]
        progress.send(.memberChanged)
        #expect(await waitUntil { store.state.drafts.count == 1 })
    }

    @Test("보이는 동안 완성 중인 요청이 있으면 첫 진입 안내의 완성 중 단계를 받는다")
    func tutorialScreenWhileCompleting() async {
        progress.completions = [
            CompletionRequestSummary(requestId: "r1", status: .completing, submittedAt: .now, createdAt: nil)
        ]
        let (store, _) = makeStore()
        #expect(store.state.tutorialScreen == nil)
        store.send(.appeared)
        #expect(await waitUntil { store.state.tutorialScreen == .completing })
        store.send(.foregroundChanged(isActive: false))
        #expect(await waitUntil { store.state.tutorialScreen == nil })
        store.send(.foregroundChanged(isActive: true))
        #expect(await waitUntil { store.state.tutorialScreen == .completing })
        store.send(.disappeared)
        #expect(await waitUntil { store.state.tutorialScreen == nil })

        progress.completions = [completed("r1", storyId: "s1")]
        store.send(.appeared)
        store.send(.refreshRequested)
        #expect(await waitUntil { store.state.completions.first?.status != .completing })
        #expect(store.state.tutorialScreen == nil)
    }

    private func draft(_ id: String, stage: CreationDraftSummary.Stage) -> CreationDraftSummary {
        let resume: CreationDraftSummary.ResumePoint =
            switch stage {
            case .keyword: .keyword
            case .generatingStorylines, .storyline: .storyline
            case .additionalInfo: .additionalInfo(storylineIndex: 0)
            case .general: .general
            }
        return CreationDraftSummary(draftId: id, stage: stage, resumePoint: resume, createdAt: nil, onServer: false)
    }

    private func completed(_ requestId: String, storyId: String) -> CompletionRequestSummary {
        CompletionRequestSummary(
            requestId: requestId,
            status: .completed(storyId: storyId, title: "제목"),
            submittedAt: .now,
            createdAt: nil
        )
    }

    private func story(_ id: String) -> StudioStory {
        StudioStory(
            id: id,
            title: "제목",
            oneLineIntro: "",
            genres: [],
            thumbnailURL: nil,
            likeCount: 0,
            turnCount: 0,
            createdAt: nil,
            visibility: .public
        )
    }

    private func submission(_ id: String, _ status: StorySubmission.Status) -> StorySubmission {
        StorySubmission(
            id: id,
            status: status,
            title: "",
            thumbnailURL: nil,
            submittedAt: nil,
            issueCount: 0,
            hasImageError: false
        )
    }
}
