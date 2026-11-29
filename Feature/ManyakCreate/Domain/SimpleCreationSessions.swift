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

    public init() {}

    /// 그 초안의 세션을 엽니다. 다른 초안이었으면 앞 세션을 버립니다.
    func open(draftId: String) {
        guard self.draftId != draftId else { return }
        self.draftId = draftId
        pendingGeneration = nil
        tagNames = [:]
    }

    /// 로그아웃 정리에서 이전 회원의 입력과 키워드 이름을 메모리에서 비웁니다.
    public nonisolated func clearUserData() async -> Bool {
        await reset()
        return true
    }

    private func reset() {
        draftId = nil
        pendingGeneration = nil
        tagNames = [:]
    }

    /// 키워드 단계가 생성을 요청했습니다. 스토리라인 단계가 받아 보냅니다.
    func requestGeneration(_ command: StorylineGenerationCommand, draftId: String, tagNames: [Int64: String]) {
        open(draftId: draftId)
        pendingGeneration = command
        self.tagNames.merge(tagNames) { _, new in new }
    }

    /// 스토리라인 단계가 보낼 생성 요청을 꺼냅니다. 한 번만 꺼낼 수 있습니다.
    func takePendingGeneration(draftId: String) -> StorylineGenerationCommand? {
        guard self.draftId == draftId else { return nil }
        defer { pendingGeneration = nil }
        return pendingGeneration
    }
}
