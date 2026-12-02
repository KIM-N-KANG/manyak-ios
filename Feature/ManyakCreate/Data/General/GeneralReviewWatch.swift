import Foundation
import ManyakCommon

/// 검수 결과를 기다리는 일반 제작 화면과 그 화면이 방금 보여 준 결과입니다.
/// 앱이 앞에 있을 때 같은 결과의 알림을 다시 띄우지 않는 데 씁니다. 메모리에만 두고 앱에 하나만 만듭니다.
@MainActor
public final class GeneralReviewWatch: ModerationResultWatching {
    /// 결과를 보여 준 뒤 같은 결과의 알림을 숨기는 시간입니다.
    static let shownWindow = Duration.seconds(120)

    private let clock: any AppClock
    private var watching: [String: Int] = [:]
    private var shown: [String: (status: String, at: ContinuousClock.Instant)] = [:]

    public init(clock: any AppClock) {
        self.clock = clock
    }

    /// 화면이 그 제출본의 결과를 조회하기 시작합니다. 새로 기다리므로 이전에 보여 준 결과는 잊습니다.
    func begin(_ submissionId: String) {
        watching[submissionId, default: 0] += 1
        shown[submissionId] = nil
    }

    func end(_ submissionId: String) {
        guard let count = watching[submissionId] else { return }
        watching[submissionId] = count > 1 ? count - 1 : nil
    }

    func didShow(_ submissionId: String, status: String) {
        shown[submissionId] = (status, clock.continuousNow())
    }

    public func suppressesNotification(submissionId: String, status: String) -> Bool {
        if watching[submissionId] != nil { return true }
        guard let record = shown[submissionId], record.status == status else { return false }
        return clock.continuousNow() - record.at < Self.shownWindow
    }
}
