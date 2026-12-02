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
    @ObservationIgnored private(set) var storylines: StorylineSessionResult?
    /// 기기 기록에 함께 쓰는 서버 초안 기준 version입니다. 새 제작은 서버에 아직 없는 서버 세션이라 0이고
    /// 기기 기록에서 이어 가면 그 행의 값입니다.
    @ObservationIgnored var serverDraftVersion: Int64? = 0
    /// 내용 거절로 키워드 단계에 돌아갈 때 채울 입력입니다. 키워드 단계가 한 번 꺼냅니다.
    @ObservationIgnored private var rejectedKeywords: KeywordDraftSnapshot?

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
        serverDraftVersion = 0
        rejectedKeywords = nil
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

    /// 거절된 요청의 선택 입력을 남깁니다.
    func rejectKeywords(_ snapshot: KeywordDraftSnapshot, draftId: String) {
        guard self.draftId == draftId else { return }
        rejectedKeywords = snapshot
    }

    func takeRejectedKeywords(draftId: String) -> KeywordDraftSnapshot? {
        guard self.draftId == draftId else { return nil }
        defer { rejectedKeywords = nil }
        return rejectedKeywords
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
}
