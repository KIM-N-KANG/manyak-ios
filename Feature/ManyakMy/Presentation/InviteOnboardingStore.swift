import ManyakAnalytics
import ManyakCommon
import Observation

public enum InviteOnboardingIntent: Sendable {
    /// 시트가 보였습니다. 보인 기록은 한 번만 남깁니다.
    case appeared
    case codeChanged(String)
    case submit
    /// 닫기입니다. 등록 자격은 남고 이번 실행에서는 다시 보이지 않습니다.
    case skip
}

public enum InviteOnboardingEvent: Sendable {
    case policyChanged(inviteReward: Int?)
    case redeem(InviteRedeemEvent)
    case closed
}

public enum InviteOnboardingEffect: Equatable, Sendable {
    /// 등록했습니다. 화면이 지급 결과를 알리고 시트를 닫습니다.
    case redeemed(amount: Int)
    /// 닫기로 닫았습니다.
    case dismissed
}

public struct InviteOnboardingState: Equatable, Sendable {
    var inviteReward: Int?
    var redeem = InviteRedeemState()
    /// 등록이나 닫기로 이번 실행의 안내를 끝냈습니다. 시트를 다시 띄우지 않습니다.
    var isClosed = false

    /// 제출 중에는 입력, 등록과 닫기를 잠급니다.
    var isLocked: Bool {
        redeem.isSubmitting || isClosed
    }
}

/// 가입 뒤 다음 실행의 홈에서 여는 초대 코드 안내 시트의 Store입니다.
///
/// 지급과 닫기 기록을 따로 둡니다. 등록이 성공하면 닫기 기록(`acknowledge`)을 남기고 지급 결과를 알립니다.
/// 닫기 기록은 UserDefaults라 쓰기 결과를 돌려주지 않아 실패 상태를 두지 않고, 보상을 다시 요청하는 경로도 없습니다.
@MainActor
public final class InviteOnboardingStore: MviStore<
    InviteOnboardingIntent, InviteOnboardingEvent, InviteOnboardingState, InviteOnboardingEffect
>
{
    private enum Work: Hashable {
        case policy
        case redeem
    }

    private let onboarding: any InviteOnboardingRecording
    private let policy: any CreditPolicyAccess
    private let redeemer: InviteRedeemController
    private let analytics: any AnalyticsTracking
    private var hasAppeared = false

    public convenience init(
        api: InviteAPI,
        onboarding: InviteOnboardingRepository,
        profiles: MemberProfileRepository,
        policy: any CreditPolicyAccess,
        analytics: any AnalyticsTracking
    ) {
        self.init(
            redeemer: InviteRedeemController(api: api, profiles: profiles, analytics: analytics, source: .onboarding),
            onboarding: onboarding,
            policy: policy,
            analytics: analytics
        )
    }

    init(
        redeemer: InviteRedeemController,
        onboarding: any InviteOnboardingRecording,
        policy: any CreditPolicyAccess,
        analytics: any AnalyticsTracking
    ) {
        self.redeemer = redeemer
        self.onboarding = onboarding
        self.policy = policy
        self.analytics = analytics
        super.init(initialState: InviteOnboardingState(inviteReward: policy.policy?.inviteReward))
    }

    public override func handle(_ intent: InviteOnboardingIntent) async {
        switch intent {
        case .appeared:
            guard !hasAppeared else { return }
            hasAppeared = true
            analytics.track(.inviteOnboardingShown)
            observePolicy()
        case .codeChanged(let code):
            dispatch(.redeem(.codeChanged(code)))
        case .submit:
            // 보낼 코드와 잠금은 앞서 보낸 입력이 반영된 `state`에서 읽습니다.
            await awaitDispatchedEvents()
            submit()
        case .skip:
            await awaitDispatchedEvents()
            guard !state.isLocked, !isRunning(Work.redeem) else { return }
            analytics.track(.inviteOnboardingSkipped)
            onboarding.acknowledge()
            dispatch(.closed)
            emit(.dismissed)
        }
    }

    public override nonisolated static func reduce(
        _ state: InviteOnboardingState,
        _ event: InviteOnboardingEvent
    ) -> InviteOnboardingState {
        var state = state
        switch event {
        case .policyChanged(let reward):
            state.inviteReward = reward
        case .redeem(.codeChanged) where state.isLocked:
            break
        case .redeem(let event):
            state.redeem = state.redeem.reduced(event)
        case .closed:
            state.isClosed = true
        }
        return state
    }

    private func observePolicy() {
        let policy = policy
        let rewards = Observations { policy.policy?.inviteReward }
        launch(Work.policy) { output throws(CancellationError) in
            for await reward in rewards {
                await output.send(.policyChanged(inviteReward: reward))
            }
        }
    }

    private func submit() {
        guard !state.isLocked else { return }
        let code = state.redeem.code
        let redeemer = redeemer
        let onboarding = onboarding
        let started = launch(Work.redeem) { output throws(CancellationError) in
            switch try await redeemer.redeem(code) {
            case .success(let redemption):
                // 지급 결과를 받은 즉시 닫기 기록을 남깁니다. 시트가 닫히기 전에 앱이 끝나도 다시 안내하지 않습니다.
                await onboarding.acknowledge()
                await output.send(.closed)
                await output.emit(.redeemed(amount: redemption.amount))
            case .failure(let failure):
                await output.send(.redeem(.failed(failure)))
            }
        }
        if started {
            dispatch(.redeem(.submittingChanged(true)))
        }
    }
}

/// 초대 안내 시트가 닫기를 기록하는 통로입니다. 앱은 `InviteOnboardingRepository`를 넘깁니다.
@MainActor
protocol InviteOnboardingRecording: AnyObject, Sendable {
    func acknowledge()
}

extension InviteOnboardingRepository: InviteOnboardingRecording {}
