import ManyakCommon

/// 간편 제작 키워드 단계가 읽는 서버 목록입니다. 토큰 없이 보냅니다.
public protocol KeywordCatalogSource: Sendable {
    /// 인물 특징 키워드입니다. 서버 순서를 지킵니다.
    func keywordTags() async throws(CancellationError) -> DomainResult<[StoryTag]>
    /// 빈 검색어는 전체와 대표 장르를, 검색어가 있으면 그 결과를 `genres`에 줍니다.
    func genres(query: String) async throws(CancellationError) -> DomainResult<GenreCatalog>
}

/// 간편 제작 추가 정보 단계가 읽는 화풍 목록입니다. 토큰 없이 보냅니다.
public protocol ArtStyleCatalogSource: Sendable {
    func artStyles() async throws(CancellationError) -> DomainResult<[ArtStyle]>
}

/// 스토리라인 생성, 복구 조회와 평가 요청입니다.
public protocol StorylineRequests: Sendable {
    func generate(
        _ command: StorylineGenerationCommand
    ) async throws(CancellationError) -> DomainResult<StorylineGeneration>
    func creationStatus(requestId: String) async throws(CancellationError) -> DomainResult<CreationRequestStatus>
    /// `nil`은 평가를 지웁니다.
    func rate(storylineId: Int64, rating: StorylineRating?) async throws(CancellationError) -> DomainResult<Void>
}

/// 스토리라인 단계가 읽고 쓰는 기기 기록입니다. 해석하지 못한 행은 없는 것으로 봅니다.
enum StorylineRecord: Equatable, Sendable {
    /// 생성 요청을 보냈고 결과를 아직 받지 못했습니다.
    case generating(StorylineGenerationCommand, serverDraftVersion: Int64?)
    /// 생성 결과와 그 결과를 만든 요청입니다.
    case result(
        StorylineGeneration,
        command: StorylineGenerationCommand,
        progress: CreationProgress,
        serverDraftVersion: Int64?
    )
}

/// 스토리라인 단계의 기기 기록 통로입니다. 지금 회원이 없거나 쓰지 못하면 `false`입니다.
@MainActor
protocol StorylineRecords: AnyObject, Sendable {
    func storylineRecord(draftId: String) async -> StorylineRecord?
    func saveGenerating(
        draftId: String,
        command: StorylineGenerationCommand,
        serverDraftVersion: Int64?
    ) async -> Bool
    func saveResult(
        draftId: String,
        generation: StorylineGeneration,
        command: StorylineGenerationCommand,
        progress: CreationProgress,
        serverDraftVersion: Int64?
    ) async -> Bool
    func removeDraftRecord(draftId: String) async -> Bool
}
