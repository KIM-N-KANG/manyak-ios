/// 신고 시트가 그리는 상태입니다. 소비 화면 Store의 State가 이 값을 가지고 `reduced(_:)`로만 바꿉니다.
///
/// 닫힌 상태에는 대상과 입력이 없으므로 다시 열면 사유 미선택과 빈 상세로 시작합니다.
public struct StoryReportState: Equatable, Sendable {
    public struct Form: Equatable, Sendable {
        /// 시트를 연 순간의 대상입니다. 열린 동안 바뀌지 않습니다.
        public let storyId: String
        public fileprivate(set) var reason: StoryReportReason?
        public fileprivate(set) var detail = ""
        /// 전송 중에는 입력, 제출과 닫기를 잠급니다.
        public fileprivate(set) var isSending = false

        public var detailLength: Int {
            StoryReportDetail.length(of: detail)
        }

        var submission: StoryReportSubmission? {
            guard let reason else { return nil }
            return StoryReportSubmission(storyId: storyId, reason: reason, detail: StoryReportDetail.payload(detail))
        }
    }

    /// `nil`이면 닫혀 있습니다.
    public private(set) var form: Form?
    /// 시작한 제출이 아직 끝나지 않았습니다. 외부 진입이 전송 중 시트를 닫아도 결과가 올 때까지 남습니다.
    public private(set) var isSubmissionPending = false

    public init() {}

    public var isPresented: Bool {
        form != nil
    }

    /// 사유를 골랐고 앞선 제출이 끝났을 때만 신고하기를 누를 수 있습니다.
    public var canSubmit: Bool {
        form?.reason != nil && !isSubmissionPending
    }

    /// 순수 함수입니다. 소비 화면 Store의 `reduce`에서 부릅니다.
    public func reduced(_ event: StoryReportEvent) -> StoryReportState {
        var next = self
        switch event {
        case .opened(let storyId):
            if form == nil {
                next.form = Form(storyId: storyId)
            }
        case .reasonSelected(let reason):
            next.updateInput { $0.reason = reason }
        case .detailChanged(let detail):
            next.updateInput { $0.detail = StoryReportDetail.limited(detail) }
        case .closed:
            if form?.isSending != true {
                next.form = nil
            }
        case .dismissedForExternalEntry:
            // 진행 중인 요청은 제출기가 끝까지 보내고 결과는 토스트로만 알립니다.
            next.form = nil
        case .submitStarted:
            if form?.submission != nil {
                next.form?.isSending = true
                next.isSubmissionPending = true
            }
        case .submitFinished(let outcome):
            next.isSubmissionPending = false
            // 전송 중인 폼만 결과를 받습니다. 외부 진입으로 닫힌 뒤 다시 연 폼은 이전 제출의 결과로 닫지 않습니다.
            guard form?.isSending == true else { break }
            switch outcome {
            case .submitted:
                next.form = nil
            case .failed, .cancelled:
                next.form?.isSending = false
            }
        }
        return next
    }

    private mutating func updateInput(_ change: (inout Form) -> Void) {
        guard var current = form, !current.isSending else { return }
        change(&current)
        form = current
    }
}

/// 신고 상태 전이의 입력입니다. 소비 화면 Store의 Event가 감싸 나릅니다.
public enum StoryReportEvent: Equatable, Sendable {
    case opened(storyId: String)
    case reasonSelected(StoryReportReason)
    case detailChanged(String)
    case closed
    /// 앱 열기 링크 같은 외부 진입이 시트를 닫았습니다. 전송 중이어도 닫습니다.
    case dismissedForExternalEntry
    case submitStarted
    case submitFinished(StoryReportOutcome)
}
