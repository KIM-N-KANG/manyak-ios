import Foundation

/// 복구 조회가 진행 중이라고 답한 완성 요청을 같은 요청으로 다시 보낼지 정하는 순수 규칙입니다.
///
/// 서버는 처리하던 프로세스가 죽어 진행 중으로 남은 요청을 스스로 끝내지 않고, 회수 기준 시간이 지난 뒤 같은
/// `requestId`가 다시 와야 회수해 재실행합니다. 그 시간 안에 다시 보내면 진행 중 충돌로 거절할 뿐 차감하지 않으므로
/// 일찍 보낸 재전송은 해가 없습니다. 다시 보낸 기록은 앱 실행 동안만 두어 다음 실행에서는 횟수를 처음부터 셉니다.
struct StuckCompletionResend: Equatable, Sendable {
    enum Decision: Equatable, Sendable {
        case wait
        case resend
        /// 다시 보내도 끝나지 않았습니다. 추가 정보 초안으로 되돌려 사용자가 다시 완성할 수 있게 합니다.
        case giveUp
    }

    /// 서버의 회수 기준 시간입니다.
    static let reclaimAfter: Duration = .seconds(300)
    /// 회수 재실행이 또 중단돼도 한 번 더 맡기도록 두 번까지 다시 보냅니다.
    static let maxResends = 2

    private(set) var count = 0
    private(set) var lastSentAt: ContinuousClock.Instant?

    /// 처음 재전송은 제출 시각부터, 그 뒤는 직전 재전송부터 회수 기준 시간이 지나야 합니다.
    /// 제출 시각은 앱을 다시 실행해도 남도록 저장된 벽시계 값입니다.
    func decide(submittedAt: Date, now: Date, continuousNow: ContinuousClock.Instant) -> Decision {
        guard let lastSentAt else {
            return now.timeIntervalSince(submittedAt) >= Double(Self.reclaimAfter.components.seconds) ? .resend : .wait
        }
        guard continuousNow - lastSentAt >= Self.reclaimAfter else { return .wait }
        return count >= Self.maxResends ? .giveUp : .resend
    }

    func resent(at instant: ContinuousClock.Instant) -> StuckCompletionResend {
        var next = self
        next.count += 1
        next.lastSentAt = instant
        return next
    }
}
