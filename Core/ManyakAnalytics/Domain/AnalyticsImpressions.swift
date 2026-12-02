import ManyakCommon

/// 같은 항목의 유효 노출을 30초 안에 다시 세지 않습니다. 화면 하나가 하나씩 가집니다.
/// 키는 보통 항목 ID이고, 한 화면에 같은 항목이 여러 번 나오면 구역 ID를 앞에 붙입니다.
public struct AnalyticsImpressions {
    public static let window = Duration.seconds(30)

    private let clock: any AppClock
    private var lastRecorded: [String: ContinuousClock.Instant] = [:]

    public init(clock: any AppClock) {
        self.clock = clock
    }

    public mutating func shouldRecord(_ key: String) -> Bool {
        let now = clock.continuousNow()
        if let last = lastRecorded[key], now < last.advanced(by: Self.window) { return false }
        lastRecorded[key] = now
        return true
    }
}
