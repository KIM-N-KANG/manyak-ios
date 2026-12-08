import Synchronization

@testable import ManyakAnalytics

/// 두 SDK 경계의 호출을 한 줄로 기록해 SDK 사이의 순서까지 확인합니다.
final class SDKCallLog: Sendable {
    enum Call: Hashable {
        case amplitudeCreated(deviceId: String, userId: String?)
        case amplitudeSetDeviceId(String)
        case amplitudeSetUserId(String?)
        case amplitudeTrack(String, [String: AnalyticsValue])
        case amplitudeSetOnce([String: String])
        case crashlyticsSetUserId(String?)
        case crashlyticsSetValue(String, key: String)
        case crashlyticsLog(String)
        case crashlyticsRecord(NonFatalReport)
    }

    private let storage = Mutex<[Call]>([])

    var calls: [Call] { storage.withLock { $0 } }

    func append(_ call: Call) {
        storage.withLock { $0.append(call) }
    }

    /// Amplitude로 나간 이벤트 이름과 프로퍼티만 순서대로 돌려줍니다.
    var trackedEvents: [(name: String, properties: [String: AnalyticsValue])] {
        calls.compactMap {
            if case .amplitudeTrack(let name, let properties) = $0 { return (name, properties) }
            return nil
        }
    }

    var crashlyticsLogs: [String] {
        calls.compactMap {
            if case .crashlyticsLog(let message) = $0 { return message }
            return nil
        }
    }
}

final class FakeAmplitude: AmplitudeClient {
    private let log: SDKCallLog
    private let session: Mutex<Int64>

    init(log: SDKCallLog, sessionId: Int64) {
        self.log = log
        session = Mutex(sessionId)
    }

    func setDeviceId(_ deviceId: String) { log.append(.amplitudeSetDeviceId(deviceId)) }
    func setUserId(_ userId: String?) { log.append(.amplitudeSetUserId(userId)) }
    func track(_ name: String, properties: [String: AnalyticsValue]) { log.append(.amplitudeTrack(name, properties)) }
    func setOnce(_ properties: [String: String]) { log.append(.amplitudeSetOnce(properties)) }
    func sessionId() -> Int64 { session.withLock { $0 } }
}

final class FakeCrashlytics: CrashlyticsClient {
    private let calls: SDKCallLog

    init(log: SDKCallLog) {
        calls = log
    }

    func setUserId(_ userId: String?) { calls.append(.crashlyticsSetUserId(userId)) }
    func setCustomValue(_ value: String, forKey key: String) { calls.append(.crashlyticsSetValue(value, key: key)) }
    func log(_ message: String) { calls.append(.crashlyticsLog(message)) }
    func record(_ report: NonFatalReport) { calls.append(.crashlyticsRecord(report)) }
}

extension Analytics {
    /// Fake SDK로 만든 어댑터입니다. `hasAmplitudeKey`가 거짓이면 빈 키 설정으로 만들어 Amplitude를 만들지 않습니다.
    static func fake(
        log: SDKCallLog,
        hasAmplitudeKey: Bool = true,
        hasFirebase: Bool = true,
        sessionId: Int64 = 1_700_000_000_000
    ) -> Analytics {
        Analytics(
            configuration: AnalyticsConfiguration(amplitudeAPIKey: hasAmplitudeKey ? "key" : "", isDebugBuild: false),
            makeAmplitude: { _, deviceId, userId in
                log.append(.amplitudeCreated(deviceId: deviceId, userId: userId))
                return FakeAmplitude(log: log, sessionId: sessionId)
            },
            crashlytics: hasFirebase ? FakeCrashlytics(log: log) : nil
        )
    }
}
