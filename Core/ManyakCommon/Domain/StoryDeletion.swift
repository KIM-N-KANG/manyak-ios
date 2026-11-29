/// 소유한 스토리의 삭제입니다. 스토리 상세와 제작 탭이 함께 씁니다. 구현은 `ManyakStudio`입니다.
public protocol StoryDeletion: Sendable {
    /// 이미 지워진 스토리(404)는 성공으로 봅니다.
    func deleteStory(id: String) async throws(CancellationError) -> DomainResult<Void>
}
