import Foundation
import ManyakAnalytics
import ManyakCommon
import Observation

public enum FeedbackIntent: Sendable {
    case appeared
    case bodyChanged(String)
    case emailChanged(String)
    case submit
}

public enum FeedbackEvent: Sendable {
    case bodyChanged(String)
    case emailChanged(String)
    case validated(FeedbackErrors)
    case submittingChanged(Bool)
    case submitted
}

public enum FeedbackEffect: Equatable, Sendable {
    case submitted
    case failed
}

public struct FeedbackErrors: Equatable, Sendable {
    var body = false
    var email = false
}

public struct FeedbackState: Equatable, Sendable {
    var body = ""
    var email = ""
    var errors = FeedbackErrors()
    var isSubmitting = false
}

/// 피드백 화면의 Store입니다. 본문은 필수, 답변 받을 이메일은 선택입니다.
///
/// 성공하면 입력을 비우고 감사 안내를 냅니다. 실패하면 입력을 둡니다.
@MainActor
public final class FeedbackStore: MviStore<FeedbackIntent, FeedbackEvent, FeedbackState, FeedbackEffect> {
    private enum Work: Hashable {
        case submit
    }

    private let api: any FeedbackSending
    private let analytics: any AnalyticsTracking
    private var hasAppeared = false

    public convenience init(api: FeedbackAPI, analytics: any AnalyticsTracking) {
        self.init(sender: api, analytics: analytics)
    }

    init(sender api: any FeedbackSending, analytics: any AnalyticsTracking) {
        self.api = api
        self.analytics = analytics
        super.init(initialState: FeedbackState())
    }

    public override func handle(_ intent: FeedbackIntent) async {
        switch intent {
        case .appeared:
            guard !hasAppeared else { return }
            hasAppeared = true
            analytics.track(.feedbackViewed)
        // 제출 중 입력 잠금은 `reduce`가 합니다.
        case .bodyChanged(let body):
            dispatch(.bodyChanged(body))
        case .emailChanged(let email):
            dispatch(.emailChanged(email))
        case .submit:
            // 보낼 값은 앞서 보낸 입력이 반영된 `state`에서 읽습니다.
            await awaitDispatchedEvents()
            submit()
        }
    }

    public override nonisolated static func reduce(_ state: FeedbackState, _ event: FeedbackEvent) -> FeedbackState {
        var state = state
        switch event {
        case .bodyChanged(let body):
            guard !state.isSubmitting else { break }
            state.body = limitedBody(body)
            // 공백만 입력한 동안은 오류를 남깁니다.
            state.errors.body = state.errors.body && state.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .emailChanged(let email):
            guard !state.isSubmitting else { break }
            state.email = limitedEmail(email)
            state.errors.email = false
        case .validated(let errors):
            state.errors = errors
        case .submittingChanged(let isSubmitting):
            state.isSubmitting = isSubmitting
        case .submitted:
            state = FeedbackState()
        }
        return state
    }

    nonisolated static func limitedBody(_ body: String) -> String {
        FeedbackRule.prefix(body, units: FeedbackRule.bodyMaxLength)
    }

    nonisolated static func limitedEmail(_ email: String) -> String {
        FeedbackRule.prefix(email, units: FeedbackRule.emailMaxLength)
    }

    private func submit() {
        guard !state.isSubmitting else { return }
        let body = state.body.trimmingCharacters(in: .whitespacesAndNewlines)
        let email = state.email.trimmingCharacters(in: .whitespacesAndNewlines)
        let errors = FeedbackErrors(body: body.isEmpty, email: !FeedbackRule.isValidEmail(email))
        dispatch(.validated(errors))
        guard !errors.body, !errors.email else { return }
        let api = api
        let started = launch(Work.submit) { output throws(CancellationError) in
            switch try await api.send(body: body, email: email.isEmpty ? nil : email) {
            case .success:
                await output.send(.submitted)
                await output.emit(.submitted)
            case .failure:
                await output.send(.submittingChanged(false))
                await output.emit(.failed)
            }
        }
        guard started else { return }
        analytics.track(.feedbackFormSubmitted)
        dispatch(.submittingChanged(true))
    }
}
