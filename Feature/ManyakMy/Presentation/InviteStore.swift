import Foundation
import ManyakAnalytics
import ManyakCommon
import Observation

public enum InviteIntent: Sendable {
    case appeared
    case retry
    case copyTapped
    case shareTapped
    case codeChanged(String)
    case submitCode
}

public enum InviteEvent: Sendable {
    case policyChanged(inviteReward: Int?)
    case loadChanged(InviteLoad)
    case loaded(InviteInfo)
    case redeem(InviteRedeemEvent)
}

public enum InviteEffect: Equatable, Sendable {
    /// 화면이 시스템 클립보드에 코드를 넣습니다.
    case copy(String)
    case redeemed(amount: Int)
}

public struct InviteShareContent: Equatable, Sendable {
    let subject: String
    let message: String
}

public enum InviteLoad: Equatable, Sendable {
    case loading
    case failed
    case ready
}

public struct InviteState: Equatable, Sendable {
    var inviteReward: Int?
    var load = InviteLoad.loading
    var invite: InviteInfo?
    var redeem = InviteRedeemState()

    /// 코드가 있을 때만 복사와 공유를 누를 수 있습니다.
    var code: String? {
        invite?.code.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// 코드, 횟수, 상한이 모두 있을 때만 보입니다.
    var monthlyReward: (count: Int, limit: Int)? {
        guard code != nil, let count = invite?.monthlyRewardCount, let limit = invite?.monthlyRewardLimit else {
            return nil
        }
        return (count, limit)
    }
}

/// 친구 초대 화면의 Store입니다. 보상 수치는 서버 정책값을 씁니다.
@MainActor
public final class InviteStore: MviStore<InviteIntent, InviteEvent, InviteState, InviteEffect> {
    private enum Work: Hashable {
        case policy
        case load
        case redeem
    }

    private let api: any InviteRequests
    private let policy: any CreditPolicyAccess
    private let redeemer: InviteRedeemController
    private let analytics: any AnalyticsTracking
    private let shareURL: URL?
    private var hasAppeared = false

    /// - Parameter shareURL: 공유 문구 끝에 붙는 웹 주소(`ManyakWebURL`)입니다. 없으면 주소 줄을 빼고 공유합니다.
    public convenience init(
        api: InviteAPI,
        profiles: MemberProfileRepository,
        policy: any CreditPolicyAccess,
        analytics: any AnalyticsTracking,
        shareURL: URL?
    ) {
        self.init(requests: api, profiles: profiles, policy: policy, analytics: analytics, shareURL: shareURL)
    }

    init(
        requests api: any InviteRequests,
        profiles: any InviteProfileRefreshing,
        policy: any CreditPolicyAccess,
        analytics: any AnalyticsTracking,
        shareURL: URL?
    ) {
        self.api = api
        self.policy = policy
        self.analytics = analytics
        self.shareURL = shareURL
        redeemer = InviteRedeemController(api: api, profiles: profiles, analytics: analytics, source: .invitePage)
        super.init(initialState: InviteState(inviteReward: policy.policy?.inviteReward))
    }

    /// 시스템 공유 버튼에 넘길 문구입니다. 코드가 없으면 `nil`입니다.
    var shareContent: InviteShareContent? {
        state.code.map { InviteText.share(code: $0, reward: state.inviteReward, url: shareURL) }
    }

    public override func handle(_ intent: InviteIntent) async {
        switch intent {
        case .appeared:
            guard !hasAppeared else { return }
            hasAppeared = true
            analytics.track(.inviteViewed)
            observePolicy()
            load()
        case .retry:
            load()
        case .copyTapped:
            guard let code = state.code else { return }
            analytics.track(.inviteCopyButtonClicked)
            emit(.copy(code))
        case .shareTapped:
            // 시스템 공유 버튼이 시트를 열므로 여기서는 기록만 합니다.
            guard state.code != nil else { return }
            analytics.track(.inviteShareButtonClicked)
        case .codeChanged(let code):
            dispatch(.redeem(.codeChanged(code)))
        case .submitCode:
            // 보낼 코드는 앞서 보낸 입력이 반영된 `state`에서 읽습니다.
            await awaitDispatchedEvents()
            submitCode()
        }
    }

    public override nonisolated static func reduce(_ state: InviteState, _ event: InviteEvent) -> InviteState {
        var state = state
        switch event {
        case .policyChanged(let reward):
            state.inviteReward = reward
        case .loadChanged(let load):
            state.load = load
        case .loaded(let invite):
            state.invite = invite
            state.load = .ready
        case .redeem(.codeChanged) where state.redeem.isSubmitting:
            break
        case .redeem(let event):
            state.redeem = state.redeem.reduced(event)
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

    private func load() {
        let api = api
        dispatch(.loadChanged(.loading))
        launch(Work.load, policy: .restart) { output throws(CancellationError) in
            switch try await api.invite() {
            case .success(let invite): await output.send(.loaded(invite))
            case .failure: await output.send(.loadChanged(.failed))
            }
        }
    }

    private func submitCode() {
        let code = state.redeem.code
        let redeemer = redeemer
        let started = launch(Work.redeem) { output throws(CancellationError) in
            switch try await redeemer.redeem(code) {
            case .success(let redemption):
                await output.send(.redeem(.submittingChanged(false)))
                await output.send(.redeem(.redeemed))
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
