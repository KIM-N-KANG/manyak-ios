import ManyakCommon

/// 제작 탭의 서버 목록 요청입니다.
public protocol StudioLists: Sendable {
    func myStories() async throws(CancellationError) -> DomainResult<[StudioStory]>
    /// 제출일 최근 순입니다.
    func submissions() async throws(CancellationError) -> DomainResult<[StorySubmission]>
}
