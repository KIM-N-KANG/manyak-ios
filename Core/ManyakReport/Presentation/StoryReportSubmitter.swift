import ManyakAnalytics
import ManyakCommon

/// 신고 요청을 화면 수명과 무관하게 끝까지 보내는 앱 수명 객체입니다. 앱 조립 객체가 한 번 만들어 소비 타깃에 넘깁니다.
///
/// 신고한 화면이 스택에서 빠져 Store가 사라져도 요청을 취소하지 않고 결과 토스트와 실패 분석 이벤트를 이 객체가 냅니다.
/// 세션 종료만 `cancelAll()`로 진행 중 제출을 취소합니다.
@MainActor
public final class StoryReportSubmitter {
    private let reports: any StoryReporting
    private let analytics: any AnalyticsTracking
    private let crashes: any CrashReporting
    private let showToast: @MainActor (String) -> Void
    private var running: [UInt64: Task<StoryReportOutcome, Never>] = [:]
    private var lastID: UInt64 = 0

    /// `showToast`는 앱 토스트 센터에 짧은 토스트로 띄웁니다.
    public init(
        reports: any StoryReporting,
        analytics: any AnalyticsTracking,
        crashes: any CrashReporting,
        showToast: @escaping @MainActor (String) -> Void
    ) {
        self.reports = reports
        self.analytics = analytics
        self.crashes = crashes
        self.showToast = showToast
    }

    /// 요청을 시작하고 끝날 때까지 기다립니다.
    ///
    /// 요청은 이 객체가 가진 작업에서 실행하므로 부른 쪽의 작업이 취소돼도 요청과 안내는 끝까지 갑니다.
    public func submit(_ submission: StoryReportSubmission) async -> StoryReportOutcome {
        lastID &+= 1
        let id = lastID
        let task = Task { [reports] in
            let outcome: StoryReportOutcome
            do {
                let result = try await reports.report(submission)
                // 세션 종료로 취소한 뒤 토큰 정리 때문에 실패가 돌아와도 로그아웃 뒤에 안내하지 않습니다.
                outcome = Task.isCancelled ? .cancelled : result.outcome
            } catch {
                outcome = .cancelled
            }
            self.finish(id, with: outcome)
            return outcome
        }
        running[id] = task
        return await task.value
    }

    /// 세션 종료에서 부릅니다. 취소한 제출은 안내와 분석 이벤트를 내지 않습니다.
    public func cancelAll() {
        for task in running.values {
            task.cancel()
        }
    }

    private func finish(_ id: UInt64, with outcome: StoryReportOutcome) {
        running[id] = nil
        switch outcome {
        case .submitted:
            showToast(String(localized: "story_report_submitted", bundle: .module))
        case .failed(let error):
            analytics.track(.reportFailed(error))
            if error.isUnexpectedReportFailure {
                crashes.recordNonFatal(error)
            }
            showToast(String(localized: "story_report_failed", bundle: .module))
        case .cancelled:
            break
        }
    }
}

extension DomainError {
    /// 입력 오류, 정지 계정, 부재와 오프라인은 신고에서 예상한 실패라 보고하지 않습니다.
    fileprivate var isUnexpectedReportFailure: Bool {
        switch self {
        case .serialization, .unknown: true
        case .server(let status, _, _): status >= 500
        default: false
        }
    }
}

extension Result where Success == Void, Failure == DomainError {
    fileprivate var outcome: StoryReportOutcome {
        switch self {
        case .success: .submitted
        case .failure(let error): .failed(error)
        }
    }
}
