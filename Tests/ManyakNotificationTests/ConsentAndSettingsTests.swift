import Foundation
import ManyakCommon
import ManyakTesting
import Testing

@testable import ManyakNotification

@MainActor
private final class FakePushSettings: PushSettingsRequesting {
    var current: DomainResult<PushSettings> = .success(
        PushSettings(servicePush: true, marketingPush: false, marketingNightPush: false)
    )
    var saveResult: DomainResult<PushSettings>?
    private(set) var saved: [PushSettings] = []

    func settings() async throws(CancellationError) -> DomainResult<PushSettings> {
        current
    }

    func save(_ settings: PushSettings) async throws(CancellationError) -> DomainResult<PushSettings> {
        saved.append(settings)
        return saveResult ?? .success(settings)
    }
}

@MainActor
private final class StaticAuthorizer: NotificationAuthorizing {
    var status: NotificationAuthorization

    init(_ status: NotificationAuthorization) {
        self.status = status
    }

    func authorization() -> NotificationAuthorization {
        status
    }

    func requestAuthorization() -> Bool {
        status = .authorized
        return true
    }
}

private func makeRecord() -> MarketingConsentRecord {
    MarketingConsentRecord(defaults: UserDefaults(suiteName: "test.consent.\(UUID().uuidString)") ?? UserDefaults())
}

struct PushSettingsRuleTests {
    @Test("광고를 끄면 야간도 끄고 켤 때 야간은 켜지 않으며 광고가 꺼진 동안 야간은 바꾸지 않는다")
    func toggles() {
        let on = PushSettings(servicePush: true, marketingPush: true, marketingNightPush: true)
        #expect(
            on.toggling(.marketing) == PushSettings(servicePush: true, marketingPush: false, marketingNightPush: false)
        )
        let off = PushSettings(servicePush: true, marketingPush: false, marketingNightPush: false)
        #expect(
            off.toggling(.marketing) == PushSettings(servicePush: true, marketingPush: true, marketingNightPush: false)
        )
        #expect(off.toggling(.night) == nil)
        #expect(off.toggling(.service)?.servicePush == false)
    }

    @Test("첫 거절 뒤 세 번째 재진입부터 묻고 두 번 거절하거나 허용하면 닫는다")
    func repromptSchedule() {
        let record = makeRecord()
        #expect(record.claimEntry())
        record.markDeclined()
        #expect(
            [record.claimEntry(), record.claimEntry(), record.claimEntry(), record.claimEntry()] == [
                false, false, true, true,
            ]
        )
        record.markDeclined()
        #expect(!record.claimEntry())

        let settled = makeRecord()
        settled.markSettled()
        #expect(!settled.claimEntry())
    }

    @Test("처리 결과 일시는 기기 시간대의 yyyy.MM.dd HH:mm이다")
    func noticeStamp() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Seoul") ?? .current
        #expect(
            SettingsText.stamp(Date(timeIntervalSince1970: 1_800_000_000), calendar: calendar) == "2027.01.15 17:00"
        )
    }
}

@MainActor
struct MarketingConsentFlowTests {
    @Test("동의 시트에서 허용하면 서비스 값을 두고 광고만 켜 저장한 뒤 처리 결과를 보인다")
    func acceptFromConsentSheet() async {
        let api = FakePushSettings()
        let record = makeRecord()
        let flow = MarketingConsentFlow(
            requests: api,
            record: record,
            authorizer: StaticAuthorizer(.authorized),
            clock: ManualClock(),
            onSaveFailed: { _ in }
        )

        await flow.answerFromConsentSheet(true)

        #expect(api.saved == [PushSettings(servicePush: true, marketingPush: true, marketingNightPush: false)])
        #expect(flow.notice?.change == .marketingOn)
        #expect(!record.claimEntry())
    }

    @Test("동의 시트에서 거절하면 첫 거절만 기록하고 서버에 보내지 않는다")
    func declineFromConsentSheet() async {
        let api = FakePushSettings()
        let record = makeRecord()
        let flow = MarketingConsentFlow(
            requests: api,
            record: record,
            authorizer: StaticAuthorizer(.authorized),
            clock: ManualClock(),
            onSaveFailed: { _ in }
        )

        await flow.answerFromConsentSheet(false)
        await flow.prepareReask()

        #expect(api.saved.isEmpty)
        #expect(flow.reask == .hidden)
        #expect(!record.claimEntry())
    }

    @Test("재질문은 기기 알림이 허용이고 서버가 광고 미동의일 때만 열고 저장에 실패하면 다시 묻는다")
    func reaskConditions() async {
        let api = FakePushSettings()
        var failures = 0
        let denied = MarketingConsentFlow(
            requests: api,
            record: makeRecord(),
            authorizer: StaticAuthorizer(.denied),
            clock: ManualClock(),
            onSaveFailed: { _ in }
        )
        await denied.prepareReask()
        #expect(denied.reask == .hidden)

        let flow = MarketingConsentFlow(
            requests: api,
            record: makeRecord(),
            authorizer: StaticAuthorizer(.authorized),
            clock: ManualClock(),
            onSaveFailed: { _ in failures += 1 }
        )
        await flow.prepareReask()
        #expect(flow.reask == .asking)
        #expect(flow.reaskAttempt == 1)

        api.saveResult = .failure(.network)
        await flow.accept()
        #expect(flow.reask == .asking)
        // 알림창은 받기를 누르면 내려가므로 묻는 차례 번호가 바뀌어야 다시 뜬다.
        #expect(flow.reaskAttempt == 2)
        #expect(failures == 1)

        flow.decline()
        #expect(flow.reask == .hidden)
        #expect(flow.notice == nil)
    }

    @Test("회원이 바뀌는 동안 끝난 저장은 처리 결과를 남기지 않는다")
    func resetDiscardsLateResult() async {
        let flow = MarketingConsentFlow(
            requests: FakePushSettings(),
            record: makeRecord(),
            authorizer: StaticAuthorizer(.authorized),
            clock: ManualClock(),
            onSaveFailed: { _ in }
        )
        await flow.prepareReask()
        #expect(flow.reask == .asking)

        let accepting = Task { await flow.accept() }
        flow.reset()
        await accepting.value

        #expect(flow.notice == nil)
        #expect(flow.reask == .hidden)
    }

    @Test("동의 시트의 답이 오면 그사이 연 재질문을 거둔다")
    func answerClosesPendingReask() async {
        let flow = MarketingConsentFlow(
            requests: FakePushSettings(),
            record: makeRecord(),
            authorizer: StaticAuthorizer(.authorized),
            clock: ManualClock(),
            onSaveFailed: { _ in }
        )
        await flow.prepareReask()
        #expect(flow.reask == .asking)

        await flow.answerFromConsentSheet(false)

        #expect(flow.reask == .hidden)
    }

    @Test("처리 결과를 닫을 때 기기 알림이 꺼져 있으면 안내가 필요하다")
    func dismissNoticeHint() async {
        let flow = MarketingConsentFlow(
            requests: FakePushSettings(),
            record: makeRecord(),
            authorizer: StaticAuthorizer(.denied),
            clock: ManualClock(),
            onSaveFailed: { _ in }
        )
        await flow.answerFromConsentSheet(true)
        #expect(await flow.dismissNotice())
        #expect(flow.notice == nil)
    }
}

@MainActor
struct NotificationSettingsStoreTests {
    @Test("광고를 켜면 저장하고 처리 결과를 보이며 실패하면 되돌리고 알린다")
    func toggleMarketing() async {
        let api = FakePushSettings()
        let store = NotificationSettingsStore(
            requests: api,
            authorizer: StaticAuthorizer(.authorized),
            clock: ManualClock()
        )
        store.send(.appeared)
        #expect(await waitUntil { store.state.settings != nil && store.state.authorization == .authorized })

        store.send(.toggle(.marketing))
        #expect(await waitUntil { store.state.notice?.change == .marketingOn && !store.state.isSaving })
        store.send(.dismissNotice)

        api.saveResult = .failure(.network)
        var effects = store.effects().makeAsyncIterator()
        store.send(.toggle(.service))
        #expect(await effects.next() == .saveFailed)
        #expect(await waitUntil { store.state.settings?.servicePush == true && !store.state.isSaving })
        #expect(store.state.notice == nil)
    }

    @Test("기기 알림이 꺼져 있으면 스위치를 잠그고 알림 켜기는 거부면 시스템 설정을 연다")
    func deviceOff() async {
        let store = NotificationSettingsStore(
            requests: FakePushSettings(),
            authorizer: StaticAuthorizer(.denied),
            clock: ManualClock()
        )
        store.send(.appeared)
        #expect(await waitUntil { store.state.isDeviceOff && store.state.settings != nil })
        #expect(!store.state.switchesEnabled)

        var effects = store.effects().makeAsyncIterator()
        store.send(.enableNotifications)
        #expect(await effects.next() == .openSystemSettings)
    }
}
