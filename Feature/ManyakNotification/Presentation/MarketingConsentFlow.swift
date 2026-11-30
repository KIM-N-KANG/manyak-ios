import Foundation
import ManyakCommon
import Observation

/// 광고성 알림 동의의 첫 답 저장과 재질문입니다. 앱 조립 객체가 하나 두고 메인 셸이 차례를 줍니다.
///
/// 순서는 알림 권한 응답, 필수 동의 시트의 선택 답 저장과 처리 결과, 초대 안내, 재질문입니다. 저장 중이거나 처리 결과가
/// 떠 있는 동안(`isBusy`)에는 다음 안내를 시작하지 않습니다.
@MainActor
@Observable
public final class MarketingConsentFlow {
    /// 재질문 알림창의 차례입니다. `asking`일 때만 알림창이 떠 있고, 받기를 누른 뒤 저장하는 동안은 `submitting`입니다.
    public enum Reask: Equatable, Sendable {
        case hidden
        case asking
        case submitting
    }

    public private(set) var reask = Reask.hidden
    /// 묻는 차례가 될 때마다 오릅니다. 저장 실패로 다시 묻는 차례가 화면에 바뀐 값으로 보이지 않아도 알림창을 다시 띄웁니다.
    public private(set) var reaskAttempt = 0
    /// 저장에 성공한 처리 결과입니다. 닫을 때까지 알림창으로 보입니다.
    public private(set) var notice: ConsentNotice?
    public private(set) var isSavingAnswer = false

    @ObservationIgnored private let api: any PushSettingsRequesting
    @ObservationIgnored private let record: MarketingConsentRecord
    @ObservationIgnored private let authorizer: any NotificationAuthorizing
    @ObservationIgnored private let clock: any AppClock
    @ObservationIgnored private let onSaveFailed: @MainActor (String) -> Void
    @ObservationIgnored private var askedSettings: PushSettings?
    /// 이번 회원 화면에서 재질문을 판정했습니다. 회원 세션이 끝나면 풀어 같은 실행의 재로그인도 판정합니다.
    @ObservationIgnored private var hasPrepared = false
    /// 회원이 바뀌거나 동의 시트의 답이 오면 올립니다. 기다리는 동안 바뀌었으면 결과를 쓰지 않습니다.
    @ObservationIgnored private var epoch = 0

    public convenience init(
        api: PushSettingsAPI,
        record: MarketingConsentRecord,
        authorizer: any NotificationAuthorizing,
        clock: any AppClock,
        onSaveFailed: @escaping @MainActor (String) -> Void
    ) {
        self.init(requests: api, record: record, authorizer: authorizer, clock: clock, onSaveFailed: onSaveFailed)
    }

    init(
        requests api: any PushSettingsRequesting,
        record: MarketingConsentRecord,
        authorizer: any NotificationAuthorizing,
        clock: any AppClock,
        onSaveFailed: @escaping @MainActor (String) -> Void
    ) {
        self.api = api
        self.record = record
        self.authorizer = authorizer
        self.clock = clock
        self.onSaveFailed = onSaveFailed
    }

    /// 처리 결과를 닫을 때 기기 알림이 꺼져 있으면 띄우는 긴 토스트 문구입니다.
    public static var deviceOffHint: String {
        SettingsText.deviceOffHint
    }

    public var isBusy: Bool {
        isSavingAnswer || notice != nil || reask != .hidden
    }

    /// 필수 동의 시트의 선택 항목 답입니다. 거절은 첫 거절로만 기록하고, 허용은 서비스 값을 유지한 채 광고만 켜 저장합니다.
    /// 저장에 실패해도 필수 동의는 끝난 상태이고 설정 화면에서 다시 고를 수 있습니다.
    public func answerFromConsentSheet(_ accepted: Bool) async {
        hasPrepared = true
        // 가입의 답은 회원 화면보다 늦게 올 수 있어 그사이 시작한 재질문을 거둡니다.
        epoch += 1
        askedSettings = nil
        if reask == .asking { reask = .hidden }
        guard accepted else {
            record.markDeclined()
            return
        }
        let started = epoch
        let answeredAt = clock.now()
        isSavingAnswer = true
        defer { if epoch == started { isSavingAnswer = false } }
        guard case .success(var settings) = try? await api.settings(), epoch == started else {
            if epoch == started { onSaveFailed(SettingsText.saveFailed) }
            return
        }
        settings.marketingPush = true
        let saved = try? await api.save(settings)
        guard epoch == started else { return }
        guard case .success = saved else {
            onSaveFailed(SettingsText.saveFailed)
            return
        }
        record.markSettled()
        notice = ConsentNotice(change: .marketingOn, at: answeredAt)
    }

    /// 권한 단계, 필수 동의와 초대 안내가 끝난 뒤 부릅니다. 재질문 차례이고 기기 알림이 허용이며 서버가 광고 미동의일 때만
    /// 알림창을 엽니다. 기기 알림이 꺼져 있으면 동의해도 받지 못하므로 묻지도 세지도 않습니다.
    public func prepareReask() async {
        guard !hasPrepared else { return }
        hasPrepared = true
        let started = epoch
        guard await authorizer.authorization() == .authorized, epoch == started, record.claimEntry() else { return }
        guard case .success(let settings) = try? await api.settings(), !settings.marketingPush, epoch == started
        else { return }
        askedSettings = settings
        reask = .asking
        reaskAttempt += 1
    }

    public func accept() async {
        guard reask == .asking, var settings = askedSettings else { return }
        let started = epoch
        let answeredAt = clock.now()
        reask = .submitting
        // 야간 광고는 별도 동의라 재질문에서 켜지 않습니다.
        settings.marketingPush = true
        let saved = try? await api.save(settings)
        guard epoch == started else { return }
        guard case .success = saved else {
            reask = .asking
            reaskAttempt += 1
            onSaveFailed(SettingsText.saveFailed)
            return
        }
        record.markSettled()
        reask = .hidden
        notice = ConsentNotice(change: .marketingOn, at: answeredAt)
    }

    /// 알림창의 닫기는 거절입니다. 받기를 누른 뒤 저장하는 동안에는 거절로 바꾸지 않습니다.
    public func decline() {
        guard reask == .asking else { return }
        record.markDeclined()
        reask = .hidden
    }

    /// 처리 결과를 닫습니다. 기기 알림이 허용이 아니면 켜야 받을 수 있다는 안내가 필요하므로 `true`를 돌려줍니다.
    public func dismissNotice() async -> Bool {
        guard notice != nil else { return false }
        notice = nil
        return await authorizer.authorization() != .authorized
    }

    /// 회원 세션이 아니게 됐습니다. 다음 회원 화면에서 다시 판정합니다.
    public func reset() {
        epoch += 1
        isSavingAnswer = false
        hasPrepared = false
        askedSettings = nil
        reask = .hidden
        notice = nil
    }
}
