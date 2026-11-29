/// 채팅이 많은 순서의 오리지널 스토리 첫 페이지입니다. 가입 온보딩이 고를 스토리로 씁니다.
///
/// 구현은 스토리 목록을 가진 홈 기능에 있고 온보딩은 이 계약만 압니다.
public protocol PopularOriginalStories: Sendable {
    func popularOriginals() async throws(CancellationError) -> DomainResult<[StorySummary]>
}
