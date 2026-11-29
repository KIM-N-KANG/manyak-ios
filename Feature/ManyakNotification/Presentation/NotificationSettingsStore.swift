import Foundation
import ManyakCommon
import Observation

public enum NotificationSettingsIntent: Sendable {
    /// 화면이 보였습니다. 기기 권한을 다시 읽고 설정이 없으면 읽습니다.
    case appeared
    /// 앱이 다시 앞으로 왔습니다. 시스템 설정에서 바꾼 권한을 반영합니다.
    case becameActive
    case retry
    case toggle(PushSettingKind)
    /// 꺼짐 안내의 알림 켜기입니다. 미결정이면 요청 창, 거부면 시스템 설정의 이 앱 알림 화면입니다.
    case enableNotifications
    case dismissNotice
}

public enum NotificationSettingsEvent: Sendable {
    case authorizationChanged(NotificationAuthorization)
    case loadStarted
    case loaded(PushSettings)
    case loadFailed(DomainError)
    case saveStarted(PushSettings)
    case saved(PushSettings, ConsentNotice?)
    case saveFailed(restoring: PushSettings)
    case noticeDismissed
}

public enum NotificationSettingsEffect: Equatable, Sendable {
    case saveFailed
    case openSystemSettings
}

public struct NotificationSettingsState: Equatable, Sendable {
    var settings: PushSettings?
    var isLoading = false
    var loadError: DomainError?
    var isSaving = false
    var authorization: NotificationAuthorization?
    var notice: ConsentNotice?

    /// 기기 알림이 허용이 아니면 안내를 두고 스위치를 잠급니다. 저장된 값은 그대로 보입니다.
    var isDeviceOff: Bool {
        authorization.map { $0 != .authorized } ?? false
    }

    var switchesEnabled: Bool {
        authorization == .authorized && !isSaving && !isLoading
    }
}

/// 알림 설정의 Store입니다. 세 값을 통째로 저장하고 실패하면 이전 값으로 되돌립니다.
/// 광고와 야간 변경이 성공하면 처리 결과 알림창을 띄웁니다.
@MainActor
public final class NotificationSettingsStore:
    MviStore<
        NotificationSettingsIntent, NotificationSettingsEvent, NotificationSettingsState, NotificationSettingsEffect
    >
{
    private enum Work: Hashable {
        case load
        case save
        case authorization
        case enable
    }

    private let api: any PushSettingsRequesting
    private let authorizer: any NotificationAuthorizing
    private let clock: any AppClock

    public convenience init(api: PushSettingsAPI, authorizer: any NotificationAuthorizing, clock: any AppClock) {
        self.init(requests: api, authorizer: authorizer, clock: clock)
    }

    init(requests api: any PushSettingsRequesting, authorizer: any NotificationAuthorizing, clock: any AppClock) {
        self.api = api
        self.authorizer = authorizer
        self.clock = clock
        super.init(initialState: NotificationSettingsState())
    }

    public override func handle(_ intent: NotificationSettingsIntent) async {
        switch intent {
        case .appeared:
            readAuthorization()
            await awaitDispatchedEvents()
            if state.settings == nil, !state.isLoading { load() }
        case .becameActive:
            readAuthorization()
        case .retry:
            await awaitDispatchedEvents()
            if !state.isLoading { load() }
        case .toggle(let kind):
            await awaitDispatchedEvents()
            guard state.switchesEnabled, let current = state.settings, let next = current.toggling(kind) else { return }
            save(next, restoring: current, kind: kind)
        case .enableNotifications:
            enableNotifications()
        case .dismissNotice:
            dispatch(.noticeDismissed)
        }
    }

    public override nonisolated static func reduce(
        _ state: NotificationSettingsState,
        _ event: NotificationSettingsEvent
    ) -> NotificationSettingsState {
        var state = state
        switch event {
        case .authorizationChanged(let authorization):
            state.authorization = authorization
        case .loadStarted:
            state.isLoading = true
            state.loadError = nil
        case .loaded(let settings):
            state.isLoading = false
            state.settings = settings
        case .loadFailed(let error):
            state.isLoading = false
            state.loadError = error
        case .saveStarted(let next):
            state.isSaving = true
            state.settings = next
        case .saved(let settings, let notice):
            state.isSaving = false
            state.settings = settings
            state.notice = notice ?? state.notice
        case .saveFailed(let previous):
            state.isSaving = false
            state.settings = previous
        case .noticeDismissed:
            state.notice = nil
        }
        return state
    }

    private func readAuthorization() {
        let authorizer = authorizer
        launch(Work.authorization, policy: .restart) { output throws(CancellationError) in
            await output.send(.authorizationChanged(authorizer.authorization()))
        }
    }

    private func load() {
        let api = api
        dispatch(.loadStarted)
        launch(Work.load, policy: .restart) { output throws(CancellationError) in
            switch try await api.settings() {
            case .success(let settings): await output.send(.loaded(settings))
            case .failure(let error): await output.send(.loadFailed(error))
            }
        }
    }

    private func save(_ next: PushSettings, restoring previous: PushSettings, kind: PushSettingKind) {
        let api = api
        let answeredAt = clock.now()
        dispatch(.saveStarted(next))
        launch(Work.save, policy: .singleFlight) { output throws(CancellationError) in
            switch try await api.save(next) {
            case .success(let saved):
                await output.send(.saved(saved, ConsentNotice.after(kind, saved: saved, at: answeredAt)))
            case .failure(let error):
                await output.send(.saveFailed(restoring: previous))
                await output.emit(.saveFailed)
                // 앱이 막는 조합을 서버가 거절했으면 값이 어긋난 것이라 다시 읽습니다.
                if case .server(400, "NIGHT_PUSH_REQUIRES_MARKETING", _) = error {
                    await output.send(.loadStarted)
                    if case .success(let fresh) = try await api.settings() {
                        await output.send(.loaded(fresh))
                    } else {
                        await output.send(.loaded(previous))
                    }
                }
            }
        }
    }

    private func enableNotifications() {
        let authorizer = authorizer
        // 요청 창이 닫히며 앱이 다시 활성이 되어도 이 작업이 취소되지 않게 권한 다시 읽기와 키를 나눕니다.
        launch(Work.enable, policy: .singleFlight) { output throws(CancellationError) in
            switch await authorizer.authorization() {
            case .notDetermined:
                _ = await authorizer.requestAuthorization()
                await output.send(.authorizationChanged(authorizer.authorization()))
            case .denied:
                await output.emit(.openSystemSettings)
            case .authorized:
                await output.send(.authorizationChanged(.authorized))
            }
        }
    }
}
