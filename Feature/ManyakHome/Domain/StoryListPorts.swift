import ManyakCommon

/// 탐색 목록의 페이지 조회입니다. 커서 없이 부르면 서버가 새로 섞은 순서의 첫 페이지를 줍니다.
public protocol ExploreStoryPages: Sendable {
    func explorePage(after cursor: String?) async throws(CancellationError) -> DomainResult<StoryPage>
}
