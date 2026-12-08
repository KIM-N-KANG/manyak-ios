import ManyakCommon
import Observation

/// 간편 제작 세션을 초안 ID에 묶어 세 단계 화면이 함께 쓰는 앱 수명 객체입니다. 앱에 하나만 둡니다.
///
/// 다른 초안 ID로 새 세션을 열면 앞 세션의 생성 대기와 메모리를 버립니다.
@MainActor
@Observable
public final class SimpleCreationSessions: UserScopedStore {
    public nonisolated let storeName = "simple-creation-sessions"

    public private(set) var draftId: String?
    /// 키워드 단계가 넘긴, 스토리라인 단계가 아직 보내지 않은 생성 요청입니다.
    @ObservationIgnored private var pendingGeneration: StorylineGenerationCommand?
    /// 생성 요청에 쓴 키워드 이름입니다. 스토리라인 단계의 선택 키워드 보기와 안내 문구가 씁니다.
    @ObservationIgnored private(set) var tagNames: [Int64: String] = [:]
    /// 보여 주는 생성 결과와 그 결과를 만든 요청, 결과 위의 진행입니다. 추가 정보 단계가 읽습니다.
    private(set) var storylines: StorylineSessionResult?
    /// 마지막으로 기기 기록이나 서버 초안에 남은 결과와 진행입니다. 지금 값과 다르면 임시 저장할 변경이 있습니다.
    private var savedStorylines: StorylineSessionResult?
    /// 기기 기록에 함께 쓰는 서버 초안 기준 version입니다. 새 제작은 서버에 아직 없는 서버 세션이라 0이고
    /// 기기 기록에서 이어 가면 그 행의 값입니다.
    @ObservationIgnored var serverDraftVersion: Int64? = 0
    /// 키워드 단계에 돌아갈 때 채울 입력입니다. 내용 거절이거나 이어 연 초안의 키워드입니다. 키워드 단계가 한 번 꺼냅니다.
    @ObservationIgnored private var returningKeywords: (snapshot: KeywordDraftSnapshot, rejected: Bool)?
    /// 앞 임시 저장입니다. 다음 저장은 이것이 끝난 뒤 그때의 입력과 version으로 보냅니다.
    @ObservationIgnored private var lastSave: Task<Void, Never>?

    public init() {}

    /// 그 초안의 세션을 엽니다. 다른 초안이었으면 앞 세션을 버립니다.
    func open(draftId: String) {
        guard self.draftId != draftId else { return }
        self.draftId = draftId
        clearMemory()
    }

    /// 로그아웃 정리에서 이전 회원의 입력과 키워드 이름을 메모리에서 비웁니다.
    public nonisolated func clearUserData() async -> Bool {
        await reset()
        return true
    }

    private func reset() {
        draftId = nil
        clearMemory()
    }

    private func clearMemory() {
        pendingGeneration = nil
        tagNames = [:]
        storylines = nil
        savedStorylines = nil
        serverDraftVersion = 0
        returningKeywords = nil
    }

    /// 퍼널을 닫았습니다. 다음에 같은 초안을 이어 가면 기기 기록에서 다시 읽습니다.
    func leave(draftId: String) {
        guard self.draftId == draftId else { return }
        reset()
    }

    func rememberTagNames(_ names: [Int64: String]) {
        tagNames.merge(names) { _, new in new }
    }

    /// 그 초안의 결과입니다. 다른 초안의 세션이면 `nil`입니다.
    func storylines(draftId: String) -> StorylineSessionResult? {
        self.draftId == draftId ? storylines : nil
    }

    /// 스토리라인이나 추가 정보 단계가 결과나 진행을 바꿨습니다. `nil`은 결과가 없어졌다는 뜻입니다.
    func updateStorylines(_ result: StorylineSessionResult?, draftId: String) {
        guard self.draftId == draftId else { return }
        storylines = result
    }

    /// 지금 결과와 진행을 이미 남은 것으로 봅니다. 기기 기록을 쓰거나 읽은 뒤 부릅니다.
    func markStorylinesSaved(draftId: String) {
        guard self.draftId == draftId else { return }
        savedStorylines = storylines
    }

    /// 마지막으로 남긴 뒤 바뀐 결과나 진행이 있습니다.
    func hasUnsavedStorylines(draftId: String) -> Bool {
        self.draftId == draftId && storylines != nil && storylines != savedStorylines
    }

    /// 마지막으로 남긴 뒤 잃을 내용이 바뀌었습니다. 보던 스토리라인 탭은 저장하지만 잃을 내용으로 보지 않습니다.
    func hasUnsavedStorylineContent(draftId: String) -> Bool {
        guard self.draftId == draftId, var current = storylines else { return false }
        guard let saved = savedStorylines else { return true }
        current.progress.activeStorylineIndex = saved.progress.activeStorylineIndex
        return current != saved
    }

    /// 거절된 요청의 선택 입력을 남깁니다.
    func rejectKeywords(_ snapshot: KeywordDraftSnapshot, draftId: String) {
        guard self.draftId == draftId else { return }
        returningKeywords = (snapshot, true)
    }

    /// 이어 연 초안이 키워드 단계였습니다. 키워드 단계가 이 입력으로 시작합니다.
    func restoreKeywords(_ snapshot: KeywordDraftSnapshot, draftId: String) {
        guard self.draftId == draftId else { return }
        returningKeywords = (snapshot, false)
    }

    func takeReturningKeywords(draftId: String) -> (snapshot: KeywordDraftSnapshot, rejected: Bool)? {
        guard self.draftId == draftId else { return nil }
        defer { returningKeywords = nil }
        return returningKeywords
    }

    // MARK: 임시 저장

    /// 결과와 진행을 저장합니다. 바뀐 것이 없으면 쓰지 않고 성공으로 봅니다. `overwriting`은 충돌을 덮어쓸 서버 version입니다.
    /// 세션이 그 사이 다른 초안으로 바뀌었으면 `nil`입니다.
    func saveStorylines(
        draftId: String,
        storage: any SimpleDraftStorage,
        overwriting: Int64? = nil
    ) async -> DraftSaveResult? {
        await serialized { [weak self] in
            guard let self, self.draftId == draftId, let current = self.storylines else { return nil }
            if let overwriting {
                self.serverDraftVersion = overwriting
            } else if current == self.savedStorylines {
                return .saved(serverDraftVersion: self.serverDraftVersion)
            }
            let result = await storage.saveStorylines(
                current,
                draftId: draftId,
                serverDraftVersion: self.serverDraftVersion
            )
            guard self.draftId == draftId else { return result }
            if case .saved(let version) = result {
                self.serverDraftVersion = version
                self.savedStorylines = current
            }
            return result
        }
    }

    /// 키워드 입력을 저장합니다. 바뀌었는지는 키워드 단계가 판단합니다.
    func saveKeywords(
        _ snapshot: KeywordDraftSnapshot,
        draftId: String,
        storage: any SimpleDraftStorage,
        overwriting: Int64? = nil
    ) async -> DraftSaveResult? {
        await serialized { [weak self] in
            guard let self, self.draftId == draftId else { return nil }
            if let overwriting { self.serverDraftVersion = overwriting }
            let result = await storage.saveKeywords(
                snapshot,
                draftId: draftId,
                serverDraftVersion: self.serverDraftVersion
            )
            if self.draftId == draftId, case .saved(let version) = result { self.serverDraftVersion = version }
            return result
        }
    }

    /// 앞에 선 임시 저장이 끝난 뒤 완성 요청을 남깁니다. 남겼으면 세션을 닫아 뒤에 선 저장이 제출한 초안을 다시 쓰지 않습니다.
    /// `submit`은 그때의 서버 초안 기준 version을 받습니다. 세션이 그 사이 다른 초안으로 바뀌었으면 남기지 않고 `false`입니다.
    func submitCompletion(
        draftId: String,
        _ submit: @escaping @MainActor (_ serverDraftVersion: Int64?) async -> Bool
    ) async -> Bool {
        await serialized { [weak self] in
            guard let self, self.draftId == draftId, await submit(self.serverDraftVersion) else { return false }
            self.reset()
            return true
        }
    }

    /// 시작한 임시 저장이 모두 끝날 때까지 기다립니다. 기다리는 사이 줄에 선 저장도 기다립니다.
    func settleSaves() async {
        while let pending = lastSave {
            await pending.value
            if lastSave == pending { return }
        }
    }

    /// 저장과 완성 요청을 한 번에 하나씩 처리합니다. 화면이 사라져 부른 작업이 취소돼도 보낸 저장은 끝까지 기다립니다.
    private func serialized<Value: Sendable>(
        _ work: @escaping @MainActor () async -> Value
    ) async -> Value {
        let previous = lastSave
        let task = Task { @MainActor in
            await previous?.value
            return await work()
        }
        lastSave = Task { _ = await task.value }
        return await task.value
    }

    /// 키워드 단계가 생성을 요청했습니다. 스토리라인 단계가 받아 보냅니다.
    func requestGeneration(_ command: StorylineGenerationCommand, draftId: String, tagNames: [Int64: String]) {
        open(draftId: draftId)
        pendingGeneration = command
        rememberTagNames(tagNames)
    }

    /// 스토리라인 단계가 보낼 생성 요청을 꺼냅니다. 한 번만 꺼낼 수 있습니다.
    func takePendingGeneration(draftId: String) -> StorylineGenerationCommand? {
        guard self.draftId == draftId else { return nil }
        defer { pendingGeneration = nil }
        return pendingGeneration
    }
}

/// 스토리라인 단계의 결과입니다.
struct StorylineSessionResult: Equatable, Sendable {
    var generation: StorylineGeneration
    /// 이 결과를 만든 요청입니다. 다시 만들기와 선택한 키워드 보기가 씁니다.
    var command: StorylineGenerationCommand
    var progress: CreationProgress
    /// 이 결과로 마지막에 낸 완성 요청입니다. 같은 입력으로 다시 완성하면 그 `requestId`를 씁니다. 새 결과에서는 비웁니다.
    var completion: StoryCompletionCommand?
}
