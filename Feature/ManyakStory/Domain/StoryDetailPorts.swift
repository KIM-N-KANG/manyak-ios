import ManyakCommon

/// 스토리 상세 조회입니다. 없거나 읽을 수 없는 스토리는 서버가 404로 답합니다.
public protocol StoryDetailSource: Sendable {
    func storyDetail(id: String) async throws(CancellationError) -> DomainResult<StoryDetail>
}

/// 좋아요 등록과 취소입니다.
public protocol StoryLiking: Sendable {
    func setLiked(_ liked: Bool, storyId: String) async throws(CancellationError) -> DomainResult<Void>
}
