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
    /// 생성 결과와 그 결과를 만든 요청입니다. `completion`은 확정 실패에서 되돌린 완성 요청입니다.
    case result(
        StorylineGeneration,
        command: StorylineGenerationCommand,
        progress: CreationProgress,
        completion: StoryCompletionCommand? = nil,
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
    func saveResult(_ result: StorylineSessionResult, draftId: String, serverDraftVersion: Int64?) async -> Bool
    func removeDraftRecord(draftId: String) async -> Bool
}

/// 제작 탭 카드로 이어서 연 초안의 출처입니다.
public enum SimpleDraftResume: Sendable {
    /// 기기 기록 카드입니다. 같은 초안 ID의 기기 기록을 먼저 쓰고 없으면 서버 초안을 읽습니다.
    case device
    /// 서버 초안 카드입니다. 같은 초안 ID의 기기 기록은 새 ID로 떼어 기기 초안으로 남기고 서버 초안을 읽습니다.
    case server
}

/// 카드로 이어서 열 때 읽은 초안입니다.
enum SimpleDraftOpening: Equatable, Sendable {
    case keyword(KeywordDraftSnapshot, serverDraftVersion: Int64?)
    case storyline(StorylineRecord)
    /// 이어 갈 입력이 없습니다. 서버에 남은 초안의 version이 있으면 다음 저장이 그 위에 씁니다.
    case notFound(serverDraftVersion: Int64?)
    /// 읽지 못했습니다. 다시 시도할 수 있습니다.
    case failed
}

/// 임시 저장이 실패한 이유입니다.
public enum DraftSaveFailure: Equatable, Sendable {
    case general
    /// 서버 초안이 이미 상한만큼 있습니다.
    case limitExceeded
    /// 입력이 서버 초안 용량을 넘었습니다.
    case tooLarge
}

/// 임시 저장 결과입니다.
public enum DraftSaveResult: Equatable, Sendable {
    /// 남겼습니다. 서버 세션이면 다음 저장의 기준 version이고(서버에서 지웠으면 0) 기기 세션이면 `nil`입니다.
    case saved(serverDraftVersion: Int64?)
    /// 다른 곳에서 먼저 저장했습니다. 서버의 지금 version입니다.
    case conflict(version: Int64)
    case failed(DraftSaveFailure)
}

/// 간편 제작 초안을 열고 저장하는 통로입니다. 서버 세션은 서버 초안에, 기기 세션은 기기 기록에 씁니다.
@MainActor
protocol SimpleDraftStorage: AnyObject, Sendable {
    func openDraft(draftId: String, from resume: SimpleDraftResume) async -> SimpleDraftOpening
    /// `serverDraftVersion`은 세션의 값입니다. `nil`은 기기 세션, 0은 서버에 아직 없는 서버 세션입니다.
    func saveKeywords(
        _ snapshot: KeywordDraftSnapshot,
        draftId: String,
        serverDraftVersion: Int64?
    ) async
        -> DraftSaveResult
    /// 서버 세션은 저장에 성공하면 그 초안의 기기 기록을 지웁니다.
    func saveStorylines(
        _ result: StorylineSessionResult,
        draftId: String,
        serverDraftVersion: Int64?
    ) async
        -> DraftSaveResult
}

/// 스토리라인과 추가 정보 단계가 쓰는 기기 기록과 초안 저장입니다.
typealias SimpleDraftRecords = StorylineRecords & SimpleDraftStorage

/// 추가 정보 단계가 완성 요청을 남기고 보내는 통로입니다.
@MainActor
protocol CompletionSubmission: AnyObject, Sendable {
    /// 요청 행을 저장하고 그 초안(`command.draftId`)의 편집 행을 지운 뒤 보냅니다. 응답은 기다리지 않습니다.
    /// 저장하지 못하면 보내지 않고 `false`입니다.
    func submitCompletion(
        _ result: StorylineSessionResult,
        command: StoryCompletionCommand,
        serverDraftVersion: Int64?
    ) async -> Bool
}

/// 추가 정보 단계의 기기 기록, 초안 저장과 완성 요청입니다.
typealias AdditionalInfoRecords = SimpleDraftRecords & CompletionSubmission
