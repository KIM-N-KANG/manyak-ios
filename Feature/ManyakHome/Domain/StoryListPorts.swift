import ManyakCommon
import Observation

/// 탐색 목록의 페이지 조회입니다. 커서 없이 부르면 서버가 새로 섞은 순서의 첫 페이지를 줍니다.
public protocol ExploreStoryPages: Sendable {
    func explorePage(after cursor: String?) async throws(CancellationError) -> DomainResult<StoryPage>
}

/// 공개 스토리 검색의 페이지 조회입니다. 다음 페이지는 같은 검색어와 받은 커서로 부릅니다.
public protocol StorySearchPages: Sendable {
    func searchPage(query: String, after cursor: String?) async throws(CancellationError) -> DomainResult<StoryPage>
}

/// 제공 장르의 대표 목록입니다. 서버가 정한 대표 순서의 장르 이름을 줍니다.
public protocol FeaturedGenreList: Sendable {
    func featuredGenres() async throws(CancellationError) -> DomainResult<[String]>
}

/// 기기의 스토리 최근 검색어입니다. 최신순이고 검색 화면이 바뀔 때마다 따라갑니다.
@MainActor
public protocol RecentStorySearchAccess: AnyObject, Observable {
    var terms: [String] { get }
    func add(_ term: String)
    func remove(_ term: String)
    func clear()
}

/// 홈 섹션 조회입니다. 서버 순서 그대로이며 카드가 없는 섹션도 담아 옵니다.
public protocol HomeSectionsSource: Sendable {
    func homeSections() async throws(CancellationError) -> DomainResult<[HomeSection]>
}
