import ManyakCommon

/// 제작 탭의 서버 목록과 제출본 삭제 요청입니다.
public protocol StudioLists: Sendable {
    func myStories() async throws(CancellationError) -> DomainResult<[StudioStory]>
    /// 제출일 최근 순입니다.
    func submissions() async throws(CancellationError) -> DomainResult<[StorySubmission]>
    /// 승인되지 않은 제출본을 지웁니다. 검토 중이면 등록 취소입니다. 이미 승인됐으면 409입니다.
    func deleteSubmission(id: String) async throws(CancellationError) -> DomainResult<Void>
}
