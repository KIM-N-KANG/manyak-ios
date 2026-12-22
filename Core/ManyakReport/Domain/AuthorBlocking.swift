import ManyakCommon

/// 스토리의 작성자를 차단하고 해제하는 요청 포트입니다. 구현은 `AuthorBlockAPI`이고 테스트는 대역을 넘깁니다.
public protocol AuthorBlocking: Sendable {
    /// 취소만 `CancellationError`로 던집니다. 이미 차단한 작성자도 성공입니다.
    func blockAuthor(ofStory storyId: String) async throws(CancellationError) -> DomainResult<Void>
    /// 차단하지 않은 작성자도 성공입니다.
    func unblockAuthor(ofStory storyId: String) async throws(CancellationError) -> DomainResult<Void>
}
