import ManyakCommon

/// 간편 제작 키워드 단계가 읽는 서버 목록입니다. 토큰 없이 보냅니다.
public protocol KeywordCatalogSource: Sendable {
    /// 인물 특징 키워드입니다. 서버 순서를 지킵니다.
    func keywordTags() async throws(CancellationError) -> DomainResult<[StoryTag]>
    /// 빈 검색어는 전체와 대표 장르를, 검색어가 있으면 그 결과를 `genres`에 줍니다.
    func genres(query: String) async throws(CancellationError) -> DomainResult<GenreCatalog>
}
