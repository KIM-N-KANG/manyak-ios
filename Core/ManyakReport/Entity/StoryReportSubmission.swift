import ManyakCommon

/// 보낼 신고 하나입니다. `detail`은 전송 변환을 거친 값입니다.
public struct StoryReportSubmission: Equatable, Sendable {
    public let storyId: String
    public let reason: StoryReportReason
    public let detail: String?

    public init(storyId: String, reason: StoryReportReason, detail: String?) {
        self.storyId = storyId
        self.reason = reason
        self.detail = detail
    }
}

/// 신고 제출의 결과입니다.
public enum StoryReportOutcome: Equatable, Sendable {
    case submitted
    case failed(DomainError)
    /// 세션 종료로 취소했습니다. 안내와 분석 이벤트가 없습니다.
    case cancelled
}
