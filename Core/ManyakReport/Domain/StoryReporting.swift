import ManyakCommon

/// 신고 요청 포트입니다. 구현은 `StoryReportAPI`이고 테스트는 대역을 넘깁니다.
public protocol StoryReporting: Sendable {
    /// 취소만 `CancellationError`로 던집니다. 같은 회원의 재신고도 성공입니다.
    func report(_ submission: StoryReportSubmission) async throws(CancellationError) -> DomainResult<Void>
}
