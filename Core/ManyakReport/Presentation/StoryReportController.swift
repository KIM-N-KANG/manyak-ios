import ManyakAnalytics
import ManyakCommon

/// 신고 시트에서 올라오는 사용자 동작입니다. 소비 화면 Store의 Intent가 감싸 나릅니다.
public enum StoryReportIntent: Equatable, Sendable {
    /// 대상이 없으면 열지 않습니다.
    case open(storyId: String?)
    case selectReason(StoryReportReason)
    case changeDetail(String)
    /// 신고 시트가 화면에 나타났습니다. 시트가 보냅니다.
    case sheetAppeared
    case close
    case submit
    /// 외부 진입이 화면 위 시트를 닫을 때 소비 화면 Store가 보냅니다.
    case dismissForExternalEntry
}

/// 신고 흐름의 절차입니다. 스토리 상세, 제작 목록, 채팅 목록과 채팅방이 화면마다 되풀이하지 않고 이 타입을 씁니다.
///
/// 신고 상태의 정본은 소비 화면 Store의 State라 이 타입은 상태를 들지 않습니다.
/// 전이는 Store의 Event로 보내고, 제출은 Store의 작업으로 시작해 앱 수명 제출기에 맡깁니다.
@MainActor
public struct StoryReportController {
    private let source: StoryReportSource
    private let submitter: StoryReportSubmitter
    private let analytics: any AnalyticsTracking

    public init(source: StoryReportSource, submitter: StoryReportSubmitter, analytics: any AnalyticsTracking) {
        self.source = source
        self.submitter = submitter
        self.analytics = analytics
    }

    /// 소비 화면 Store의 `handle(_:)`에서 부릅니다. `event`는 신고 Event를 Store의 Event로 감쌉니다.
    public func handle<Intent: Sendable, Event: Sendable, State, Effect: Sendable>(
        _ intent: StoryReportIntent,
        state: StoryReportState,
        store: MviStore<Intent, Event, State, Effect>,
        event: @escaping @Sendable (StoryReportEvent) -> Event
    ) {
        switch intent {
        case .open(let storyId):
            guard let storyId, !state.isPresented else { return }
            store.dispatch(event(.opened(storyId: storyId)))
        case .sheetAppeared:
            // 같은 차례에 열기를 두 번 받으면 둘 다 닫힌 state를 보지만 시트는 한 번만 나타나므로 여기서 셉니다.
            guard let form = state.form else { return }
            analytics.track(.reportSheetOpened(storyId: form.storyId, source: source))
        case .selectReason(let reason):
            store.dispatch(event(.reasonSelected(reason)))
        case .changeDetail(let detail):
            store.dispatch(event(.detailChanged(detail)))
        case .close:
            store.dispatch(event(.closed))
        case .dismissForExternalEntry:
            store.dispatch(event(.dismissedForExternalEntry))
        case .submit:
            guard state.canSubmit, let submission = state.form?.submission else { return }
            submit(submission, store: store, event: event)
        }
    }

    private func submit<Intent: Sendable, Event: Sendable, State, Effect: Sendable>(
        _ submission: StoryReportSubmission,
        store: MviStore<Intent, Event, State, Effect>,
        event: @escaping @Sendable (StoryReportEvent) -> Event
    ) {
        // 앞 Intent의 Event가 아직 반영되지 않은 state로는 연타를 막지 못하므로 작업 키 하나로 한 번만 보냅니다.
        // Store가 사라지면 이 작업은 결과를 기다리다 취소되지만 요청은 제출기가 끝까지 보냅니다.
        let started = store.launch(SubmitTask()) { [submitter] output throws(CancellationError) in
            let outcome = await submitter.submit(submission)
            await output.send(event(.submitFinished(outcome)))
        }
        guard started else { return }
        // 잠금을 작업 안이 아니라 여기서 보내야 뒤따르는 닫기와 입력 Event보다 먼저 반영됩니다.
        store.dispatch(event(.submitStarted))
        analytics.track(.reportSubmitted(submission))
    }

    private struct SubmitTask: Hashable, Sendable {}
}
