/// 제작 탭이 기기 진행 카드와 완성 요청을 받는 포트입니다. 구현은 제작 기능이 가지고 제작 탭은 제작 기능을 직접 참조하지 않습니다.
///
/// 모든 값은 지금 회원의 것입니다. 회원 ID가 아직 없으면 빈 목록입니다.
@MainActor
public protocol CreationProgressAccess: AnyObject, Sendable {
    /// 만들던 스토리 카드입니다. 기기 기록과 마지막으로 받은 서버 초안 목록을 합쳐 처음 저장한 시각의 최근 순으로 둡니다.
    func drafts() async -> [CreationDraftSummary]
    /// 서버 초안 목록을 다시 받습니다. 실패하면 같은 회원의 마지막 성공 목록을 둡니다. 받았으면 `true`입니다.
    @discardableResult
    func refreshDrafts() async -> Bool
    /// 완성 중이거나 방금 완성된 요청입니다.
    func completionRequests() async -> [CompletionRequestSummary]
    /// 완성 중인 요청의 결과를 서버에 확인합니다.
    func refreshCompletionRequests() async
    /// 만들던 스토리를 지웁니다. 서버 카드면 서버 초안을, 기기 카드면 기기 기록과 그 기록이 가린 서버 초안을 지웁니다.
    func discard(draftId: String, onServer: Bool) async -> Bool
    /// 완성 스토리가 내 스토리 목록에 실린 뒤 그 요청 카드를 지웁니다. 지우지 못했으면 `false`입니다.
    func deleteCompletionRequest(requestId: String) async -> Bool
    /// 기록 변화 신호입니다. 구독하는 동안의 변화만 받습니다.
    func changes() -> AsyncStream<CreationProgressChange>
}
