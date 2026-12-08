import ManyakAnalytics
import ManyakCommon
import Observation

public enum WithdrawalIntent: Sendable {
    case appeared
    case toggle(WithdrawalConfirmation)
    case submit
}

public enum WithdrawalEvent: Sendable {
    case toggled(WithdrawalConfirmation)
    case submittingChanged(Bool)
}

public enum WithdrawalEffect: Equatable, Sendable {
    case failed
}

public struct WithdrawalState: Equatable, Sendable {
    var checked: Set<WithdrawalConfirmation> = []
    var isSubmitting = false

    var canSubmit: Bool {
        checked.count == WithdrawalConfirmation.allCases.count && !isSubmitting
    }
}

/// 회원 탈퇴 화면의 Store입니다. 서버가 탈퇴를 확인(204)한 뒤에만 세션을 끝냅니다.
///
/// 실패하면 체크와 화면을 그대로 두고 다시 시도할 수 있습니다. 성공하면 종료 정리가 루트를 바꿀 때까지 잠근 채 둡니다.
@MainActor
public final class WithdrawalStore: MviStore<WithdrawalIntent, WithdrawalEvent, WithdrawalState, WithdrawalEffect> {
    private enum Work: Hashable {
        case submit
    }

    private let api: any WithdrawalRequesting
    private let analytics: any AnalyticsTracking
    private let endSession: @MainActor @Sendable () -> Void
    private var hasAppeared = false

    /// - Parameter endSession: 탈퇴 성공 뒤의 세션 종료를 시작합니다. 앱 조립 객체가 그 회원의 제작 데이터베이스 행
    ///   삭제를 한 번 시도한 뒤 종료 조정자로 정리합니다. 정리는 이 화면보다 오래 살아야 하므로 이 Store의 작업이
    ///   아니라 앱 수명 작업에서 돌립니다.
    public convenience init(
        api: WithdrawalAPI,
        analytics: any AnalyticsTracking,
        endSession: @escaping @MainActor @Sendable () -> Void
    ) {
        self.init(requests: api, analytics: analytics, endSession: endSession)
    }

    init(
        requests api: any WithdrawalRequesting,
        analytics: any AnalyticsTracking,
        endSession: @escaping @MainActor @Sendable () -> Void
    ) {
        self.api = api
        self.analytics = analytics
        self.endSession = endSession
        super.init(initialState: WithdrawalState())
    }

    public override func handle(_ intent: WithdrawalIntent) async {
        switch intent {
        case .appeared:
            guard !hasAppeared else { return }
            hasAppeared = true
            analytics.track(.withdrawalViewed)
        // 체크 계산과 제출 중 잠금은 `reduce`가 합니다.
        case .toggle(let item):
            dispatch(.toggled(item))
        case .submit:
            // 제출 가능 여부는 앞서 보낸 체크가 반영된 `state`로 판단합니다.
            await awaitDispatchedEvents()
            submit()
        }
    }

    public override nonisolated static func reduce(
        _ state: WithdrawalState,
        _ event: WithdrawalEvent
    ) -> WithdrawalState {
        var state = state
        switch event {
        case .toggled(let item):
            guard !state.isSubmitting else { break }
            if state.checked.contains(item) {
                state.checked.remove(item)
            } else {
                state.checked.insert(item)
            }
        case .submittingChanged(let isSubmitting):
            state.isSubmitting = isSubmitting
        }
        return state
    }

    private func submit() {
        guard state.canSubmit else { return }
        let api = api
        let analytics = analytics
        let endSession = endSession
        let started = launch(Work.submit) { output throws(CancellationError) in
            switch try await api.withdraw() {
            case .success:
                // 회원 식별자를 지우기 전에 보내야 탈퇴한 회원의 행동으로 남습니다.
                analytics.track(.withdrawalCompleted)
                await endSession()
            case .failure:
                await output.send(.submittingChanged(false))
                await output.emit(.failed)
            }
        }
        if started {
            dispatch(.submittingChanged(true))
        }
    }
}
