import ManyakCommon

/// 충전 화면이 회원 정보를 다시 읽는 계기입니다.
///
/// 첫 로드와 화면이 보이는 중의 포그라운드 복귀는 자동 계기라 직전 조회 성공 뒤 5초 안이면 생략합니다.
/// 당겨서 새로고침과 출석 성공 뒤에는 간격과 관계없이 읽습니다. 위에 쌓은 화면에서 돌아오는 것은 계기가 아닙니다.
enum MemberCreditRefreshTrigger: Equatable {
    case firstLoad
    case foreground
    case pullToRefresh
    case attendanceSucceeded

    var isAutomatic: Bool {
        self == .firstLoad || self == .foreground
    }
}

/// 마지막 성공 시각은 단조 시계로 잽니다. 사용자가 기기 시각을 바꿔도 간격이 늘거나 줄지 않습니다.
struct MemberCreditRefreshSchedule: Equatable {
    static let automaticInterval = Duration.seconds(5)

    private(set) var lastSuccess: ContinuousClock.Instant?

    func shouldRefresh(_ trigger: MemberCreditRefreshTrigger, at now: ContinuousClock.Instant) -> Bool {
        guard trigger.isAutomatic, let lastSuccess else { return true }
        return lastSuccess.duration(to: now) >= Self.automaticInterval
    }

    mutating func recordSuccess(at now: ContinuousClock.Instant) {
        lastSuccess = now
    }
}

/// 충전 화면들이 함께 쓰는 자동 재조회 간격 기록입니다. 앱 조립 객체가 하나만 만들어 충전 Store마다 넘깁니다.
///
/// Store는 충전 화면을 열 때마다 새로 생기므로 기록을 Store에 두면 닫았다 바로 다시 열 때 같은 조회가 반복됩니다.
@MainActor
public final class MemberCreditRefreshLimiter {
    private let clock: any AppClock
    private var schedule = MemberCreditRefreshSchedule()

    public init(clock: any AppClock) {
        self.clock = clock
    }

    func shouldRefresh(_ trigger: MemberCreditRefreshTrigger) -> Bool {
        schedule.shouldRefresh(trigger, at: clock.continuousNow())
    }

    func recordSuccess() {
        schedule.recordSuccess(at: clock.continuousNow())
    }
}
