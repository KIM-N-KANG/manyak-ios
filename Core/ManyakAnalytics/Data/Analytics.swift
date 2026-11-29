import Foundation
import ManyakCommon
import Synchronization
import os

/// Amplitude와 Crashlytics 어댑터입니다. 앱 타깃의 조립 객체가 시작 때 한 번 만듭니다.
///
/// 앱 소유 기기 ID를 넣기 전에 들어온 이벤트와 사용자 속성은 그때의 값째로 쌓아 두었다가 넣은 직후 순서대로 보냅니다.
/// SDK에 먼저 보내면 SDK가 만든 기기 ID가 붙어 요청 헤더의 기기 ID와 갈라집니다.
/// 크래시 리포트의 행동 기록은 이 대기열을 타지 않습니다. 기기 ID를 넣기 전에 앱이 죽어도 직전 행동이 남아야 합니다.
public final class Analytics: AnalyticsTracking, CrashReporting, SessionIdAccess {
    private let makeAmplitude: @Sendable (_ deviceId: String, _ userId: String?) -> (any AmplitudeClient)?
    private let debugLog: Logger?
    private let state: Mutex<State>

    /// Amplitude 키가 비어 있으면 SDK를 만들지 않습니다. `firebase`가 없으면 크래시 리포트를 남기지 않습니다.
    public convenience init(configuration: AnalyticsConfiguration, firebase: ManyakFirebase?) {
        let apiKey = configuration.amplitudeAPIKey
        self.init(
            makeAmplitude: { deviceId, userId in
                apiKey.isEmpty ? nil : AmplitudeSDKClient(apiKey: apiKey, deviceId: deviceId, userId: userId)
            },
            crashlytics: firebase.map { _ in
                FirebaseCrashlyticsClient(collectsReports: !configuration.isDebugBuild)
            },
            debugLog: configuration.isDebugBuild ? Logger(subsystem: "app.manyak", category: "Analytics") : nil
        )
    }

    init(
        makeAmplitude: @escaping @Sendable (_ deviceId: String, _ userId: String?) -> (any AmplitudeClient)?,
        crashlytics: (any CrashlyticsClient)?,
        debugLog: Logger?
    ) {
        self.makeAmplitude = makeAmplitude
        self.debugLog = debugLog
        state = Mutex(State(crashlytics: crashlytics))
    }

    // MARK: 이벤트

    public func track(_ event: AnalyticsEvent) {
        state.withLock { state in
            state.recordBreadcrumb(for: event)
            var properties = event.properties
            properties["screen_name"] = .string(event.screenName)
            properties["is_logged_in"] = .bool(state.userId != nil)
            if let userId = state.userId {
                properties["user_id"] = .string(userId)
            }
            send(.track(name: event.name, properties: properties), in: &state)
        }
    }

    /// 이미 값이 있는 사용자 속성은 덮어쓰지 않습니다. 이벤트와 같은 대기열로 기기 ID를 넣은 뒤 보냅니다.
    public func setUserPropertiesOnce(_ properties: [String: String]) {
        guard !properties.isEmpty else { return }
        state.withLock { state in
            send(.setOnce(properties), in: &state)
        }
    }

    // MARK: 식별자

    /// 앱 소유 기기 ID를 넣고 이벤트 발행을 엽니다. 첫 호출이 SDK를 만들고 쌓인 이벤트를 순서대로 보냅니다.
    /// 로그아웃의 새 기기 ID도 이 함수로 넣습니다.
    public func setDeviceId(_ deviceId: String) {
        guard !deviceId.isEmpty else {
            assertionFailure("기기 ID는 빈 값일 수 없습니다.")
            return
        }
        state.withLock { state in
            if let amplitude = state.amplitude {
                amplitude.setDeviceId(deviceId)
            } else if let amplitude = makeAmplitude(deviceId, state.userId) {
                // 설정의 nil 사용자는 SDK가 저장해 둔 이전 회원을 덮지 못합니다. 이번 실행에서 이미
                // 사용자를 정했으면 다시 넣어, 이전 실행에서 끝내지 못한 로그아웃의 회원이 되살아나지 않게 합니다.
                if state.hasDecidedUser {
                    amplitude.setUserId(state.userId)
                }
                state.amplitude = amplitude
            }
            state.isPublishing = true
            let pending = state.pending
            state.pending = []
            for call in pending {
                send(call, in: &state)
            }
        }
    }

    /// 로그인한 회원의 공개 ID를 Amplitude와 Crashlytics에 연결합니다. 기기 ID는 Crashlytics에 넣지 않습니다.
    public func identify(userId: String) {
        state.withLock { state in
            state.userId = userId
            state.hasDecidedUser = true
            state.amplitude?.setUserId(userId)
            state.crashlytics?.setUserId(userId)
        }
    }

    /// 로그아웃 정리에서 기기 ID를 바꾸기 전에 부릅니다. 새 이벤트 발행을 막고 두 SDK의 사용자를 해제합니다.
    /// 그 뒤의 이벤트는 쌓아 두었다가 `setDeviceId`로 새 기기 ID를 넣으면 보냅니다.
    public func beginDeviceIdChange() {
        state.withLock { state in
            state.isPublishing = false
            state.userId = nil
            state.hasDecidedUser = true
            state.amplitude?.setUserId(nil)
            state.crashlytics?.setUserId(nil)
        }
    }

    /// `X-Manyak-Session-Id`에 싣는 Amplitude 세션입니다. SDK가 없거나 세션이 음수이면 `nil`입니다.
    public func currentSessionId() -> Int64? {
        let sessionId = state.withLock { $0.amplitude?.sessionId() }
        return sessionId.flatMap { $0 >= 0 ? $0 : nil }
    }

    // MARK: 크래시 리포트

    public func setCrashKeys(_ keys: CrashKeys) {
        state.withLock { state in
            guard let crashlytics = state.crashlytics else { return }
            crashlytics.setCustomValue(keys.feature ?? "", forKey: "feature")
            crashlytics.setCustomValue(keys.storyId ?? "", forKey: "story_id")
            crashlytics.setCustomValue(keys.chatId ?? "", forKey: "chat_id")
        }
    }

    public func recordNonFatal(_ error: DomainError) {
        let report: NonFatalReport
        switch error {
        case .network, .serialization:
            report = NonFatalReport(errorType: error.analyticsErrorType, status: nil, requestId: nil)
        case .server(let status, _, let requestId) where status >= 500:
            report = NonFatalReport(errorType: error.analyticsErrorType, status: status, requestId: requestId)
        case .server, .unauthorized, .accountSuspended, .providerCancelled, .providerFailed, .providerNotConfigured,
            .unknown:
            // 예상한 4xx, 인증과 제공자 실패는 사용자가 복구하는 정상 분기라 보고하지 않습니다.
            return
        }
        debugLog?.debug("non-fatal \(report.errorType, privacy: .public) \(report.status ?? 0)")
        state.withLock { $0.crashlytics?.record(report) }
    }

    // MARK: 내부

    private func send(_ call: PendingCall, in state: inout State) {
        guard state.isPublishing else {
            // 기기 ID를 끝내 읽지 못하는 실행에서 메모리가 늘지 않게 가장 오래된 것부터 버립니다.
            if state.pending.count >= Self.pendingLimit {
                state.pending.removeFirst()
            }
            state.pending.append(call)
            return
        }
        switch call {
        case .track(let name, let properties):
            debugLog?.debug("\(name, privacy: .public) \(String(describing: properties), privacy: .public)")
            state.amplitude?.track(name, properties: properties)
        case .setOnce(let properties):
            debugLog?.debug("setOnce \(String(describing: properties), privacy: .public)")
            state.amplitude?.setOnce(properties)
        }
    }

    private static let pendingLimit = 1000

    private enum PendingCall {
        case track(name: String, properties: [String: AnalyticsValue])
        case setOnce([String: String])
    }

    private struct State {
        let crashlytics: (any CrashlyticsClient)?
        var amplitude: (any AmplitudeClient)?
        var isPublishing = false
        var pending: [PendingCall] = []
        var userId: String?
        /// 이번 실행에서 회원을 연결했거나 해제했는지입니다. 아니면 SDK가 저장한 사용자를 그대로 둡니다.
        var hasDecidedUser = false
        var lastLoggedScreen: String?

        init(crashlytics: (any CrashlyticsClient)?) {
            self.crashlytics = crashlytics
        }

        /// 화면 이름과 P0 행동 이벤트 이름만 남깁니다. 프로퍼티 값은 사용자 입력이 섞일 수 있어 넣지 않습니다.
        mutating func recordBreadcrumb(for event: AnalyticsEvent) {
            guard let crashlytics else { return }
            let screenName = event.screenName
            crashlytics.setCustomValue(screenName, forKey: "screen_name")
            if lastLoggedScreen != screenName {
                crashlytics.log("screen \(screenName)")
                lastLoggedScreen = screenName
            }
            if AnalyticsCatalog.p0EventNames.contains(event.name) {
                crashlytics.log("event \(event.name)")
            }
        }
    }
}
