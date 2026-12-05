import Foundation

/// 복구 조회가 진행 중이라고 답한 완성 요청을 같은 요청으로 다시 보낼지 정하는 순수 규칙입니다.
///
/// 서버는 처리하던 프로세스가 죽어 진행 중으로 남은 요청을 스스로 끝내지 않고, 회수 기준 시간이 지난 뒤 같은
/// `requestId`가 다시 와야 회수해 재실행합니다. 그 시간 안에 다시 보내면 진행 중 충돌로 거절할 뿐 차감하지 않으므로
/// 일찍 보낸 재전송은 해가 없습니다. 보낸 기록은 앱 실행 동안만 두어 다음 실행에서는 횟수를 처음부터 셉니다.
struct StuckCompletionResend: Equatable, Sendable {
    enum Decision: Equatable, Sendable {
        case wait
        case resend
        /// 다시 보내도 끝나지 않았습니다. 추가 정보 초안으로 되돌려 사용자가 다시 완성할 수 있게 합니다.
        case giveUp
    }

    /// 서버의 회수 기준 시간 300초에, 서버가 받은 시각이 보낸 시각보다 늦는 만큼의 여유를 더했습니다.
    static let resendAfter: Duration = .seconds(310)
    /// 회수 재실행이 또 중단돼도 한 번 더 맡기도록 두 번까지 다시 보냅니다.
    static let maxResends = 2

    /// 이 실행에서 멈춘 요청이라 다시 보낸 횟수입니다.
    private(set) var resendCount = 0
    /// 이 실행에서 마지막으로 보낸 시각입니다. 처음 전송, 서버에 없어 다시 보낸 것과 멈춰 다시 보낸 것을 모두 셉니다.
    private(set) var lastSentAt: ContinuousClock.Instant?

    /// 이 실행에서 보낸 적이 있으면 그때부터, 없으면 저장된 제출 시각(벽시계)부터 기다린 시간으로 판정합니다.
    func decide(submittedAt: Date, now: Date, continuousNow: ContinuousClock.Instant) -> Decision {
        let waited: Duration =
            if let lastSentAt {
                continuousNow - lastSentAt
            } else {
                .milliseconds(Int64(now.timeIntervalSince(submittedAt) * 1000))
            }
        guard waited >= Self.resendAfter else { return .wait }
        return resendCount >= Self.maxResends ? .giveUp : .resend
    }

    func sent(at instant: ContinuousClock.Instant) -> StuckCompletionResend {
        var next = self
        next.lastSentAt = instant
        return next
    }

    /// 멈춘 요청이라 다시 보내기로 한 기록입니다. 보낸 시각은 전송하면서 `sent(at:)`로 남깁니다.
    func countingResend() -> StuckCompletionResend {
        var next = self
        next.resendCount += 1
        return next
    }
}
