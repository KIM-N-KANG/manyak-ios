import Foundation
import ManyakAnalytics
import ManyakCommon

/// 초대 코드 등록 입력의 상태입니다. 친구 초대 화면과 가입 뒤 초대 안내가 같은 상태를 씁니다.
public struct InviteRedeemState: Equatable, Sendable {
    var code = ""
    var failure: InviteRedeemFailure?
    var isSubmitting = false

    var canSubmit: Bool {
        !isSubmitting
    }
}

public enum InviteRedeemEvent: Sendable {
    case codeChanged(String)
    case submittingChanged(Bool)
    case failed(InviteRedeemFailure)
    case redeemed
}

extension InviteRedeemState {
    /// 순수 함수입니다. 소비 Store의 `reduce`가 부릅니다.
    func reduced(_ event: InviteRedeemEvent) -> InviteRedeemState {
        var state = self
        switch event {
        case .codeChanged(let code):
            state.code = InviteCode.sanitized(code)
            state.failure = nil
        case .submittingChanged(let isSubmitting):
            state.isSubmitting = isSubmitting
        case .failed(let failure):
            state.failure = failure
            state.isSubmitting = false
        case .redeemed:
            state.code = ""
            state.failure = nil
        }
        return state
    }
}

/// 분석 이벤트의 `source`입니다.
enum InviteRedeemSource: String, Sendable {
    case invitePage = "invite_page"
    case onboarding
}

/// 초대 코드 등록 요청과 그 뒤 회원 정보 다시 읽기입니다. 소비 Store가 결과를 Event로 받습니다.
struct InviteRedeemController: Sendable {
    let api: any InviteRequests
    let profiles: any InviteProfileRefreshing
    let analytics: any AnalyticsTracking
    let source: InviteRedeemSource

    /// 빈 입력은 요청하지 않고 실패로 돌려줍니다. 성공하면 보상액을 돌려주고 회원 정보를 다시 읽습니다.
    func redeem(_ code: String) async throws(CancellationError) -> Result<InviteRedemption, InviteRedeemFailure> {
        let code = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty else { return .failure(.empty) }
        analytics.track(.inviteCodeInputSubmitted(source: source))
        switch try await api.redeem(code) {
        case .success(let redemption):
            analytics.track(.inviteCodeInputSucceeded(source: source))
            // 잔액을 바로 보이도록 다시 읽습니다. 실패해도 등록은 성공입니다.
            _ = try await profiles.refresh()
            return .success(redemption)
        case .failure(let error):
            let failure = InviteRedeemFailure(error)
            analytics.track(.inviteCodeInputFailed(source: source, errorType: failure.analyticsErrorType))
            return .failure(failure)
        }
    }
}

/// 초대 화면이 보내는 요청입니다. 앱은 `InviteAPI`를 넘기고 테스트는 대역을 넘깁니다.
protocol InviteRequests: Sendable {
    func invite() async throws(CancellationError) -> DomainResult<InviteInfo>
    func redeem(_ code: String) async throws(CancellationError) -> DomainResult<InviteRedemption>
}

extension InviteAPI: InviteRequests {}

/// 등록 성공 뒤 잔액을 다시 읽는 통로입니다.
protocol InviteProfileRefreshing: Sendable {
    func refresh() async throws(CancellationError) -> DomainResult<MemberProfile>
}

extension MemberProfileRepository: InviteProfileRefreshing {}
