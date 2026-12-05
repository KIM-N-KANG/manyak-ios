import AmplitudeSwift
import ManyakAnalytics

// Amplitude 인스턴스는 SDK 안의 큐로 호출을 직렬화하고, `Analytics`도 잠금 안에서만 부릅니다.
final class AmplitudeSDKClient: AmplitudeClient, @unchecked Sendable {
    private let amplitude: Amplitude

    /// 기기 ID를 설정 값으로 넘겨 SDK가 시작할 때 만드는 세션 이벤트부터 앱 소유 기기 ID를 쓰게 합니다.
    /// 만든 뒤 `setDeviceId`로 넣으면 그 사이의 자동 이벤트가 SDK가 만든 값으로 나갑니다.
    init(apiKey: String, deviceId: String, userId: String?) {
        amplitude = Amplitude(
            configuration: Configuration(
                apiKey: apiKey,
                trackingOptions: TrackingOptions(disabling: AnalyticsConfiguration.amplitudeUntrackedContext),
                // 원격 설정이 자동 수집 범위를 넓히지 않게 해 분석 기준에 없는 이벤트와 화면 문구를 보내지 않습니다.
                enableAutoCaptureRemoteConfig: false,
                userId: userId,
                deviceId: deviceId
            )
        )
    }

    func setDeviceId(_ deviceId: String) {
        amplitude.setDeviceId(deviceId: deviceId)
    }

    func setUserId(_ userId: String?) {
        amplitude.setUserId(userId: userId)
    }

    func track(_ name: String, properties: [String: AnalyticsValue]) {
        amplitude.track(eventType: name, eventProperties: properties.mapValues(\.sdkValue))
    }

    func setOnce(_ properties: [String: String]) {
        let identify = Identify()
        for (key, value) in properties {
            identify.setOnce(property: key, value: value)
        }
        amplitude.identify(identify: identify)
    }

    func sessionId() -> Int64 {
        amplitude.getSessionId()
    }
}

extension TrackingOptions {
    fileprivate convenience init(disabling fields: Set<AmplitudeContextField>) {
        self.init()
        for field in fields {
            switch field {
            case .versionName: disableTrackVersionName()
            case .osName: disableTrackOsName()
            case .osVersion: disableTrackOsVersion()
            case .deviceManufacturer: disableTrackDeviceManufacturer()
            case .deviceModel: disableTrackDeviceModel()
            case .carrier: disableTrackCarrier()
            case .ipAddress: disableTrackIpAddress()
            case .country: disableTrackCountry()
            case .region: disableTrackRegion()
            case .city: disableTrackCity()
            case .dma: disableTrackDMA()
            case .idfv: disableTrackIDFV()
            case .language: disableTrackLanguage()
            case .platform: disableTrackPlatform()
            }
        }
    }
}

extension AnalyticsValue {
    fileprivate var sdkValue: Any {
        switch self {
        case .string(let value): value
        case .int(let value): value
        case .double(let value): value
        case .bool(let value): value
        }
    }
}
