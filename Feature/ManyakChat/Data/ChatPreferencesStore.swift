import Foundation

// UserDefaults는 문서상 여러 스레드에서 써도 안전하지만 SDK가 Sendable로 표시하지 않습니다.
// 이 타입은 생성 뒤 바뀌지 않는 참조만 들고 있습니다.

/// 채팅 기기 설정을 기기 suite에 둡니다. 키 이름은 Android DataStore와 같고 출시 뒤 바꾸지 않습니다.
/// 회원 정리 대상이 아닙니다.
public struct ChatPreferencesStore: ChatDevicePreferences, @unchecked Sendable {
    static let inputModeKey = "chat_input_mode"
    static let choicesKey = "chat_choices_enabled"
    static let realtimeImageKey = "chat_realtime_image_enabled"
    static let completedTurnCountKey = "chat_completed_turn_count"
    static let tourSeenKey = "chat_tour_seen"
    static let choicesHintSeenKey = "chat_choices_hint_seen"
    /// 안내 판정은 2회 순간 한 번이라 그 너머는 세지 않습니다.
    static let completedTurnCountCap = 3

    private let defaults: UserDefaults

    /// - Parameter defaults: 기기 suite입니다.
    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// 저장값이 없거나 모르는 값이면 블럭 입력입니다.
    public var inputMode: ChatInputMode {
        defaults.string(forKey: Self.inputModeKey).flatMap(ChatInputMode.init(rawValue:)) ?? .block
    }

    public func setInputMode(_ mode: ChatInputMode) {
        defaults.set(mode.rawValue, forKey: Self.inputModeKey)
    }

    public var choicesEnabled: Bool {
        defaults.object(forKey: Self.choicesKey) as? Bool ?? true
    }

    public func setChoicesEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: Self.choicesKey)
    }

    public var realtimeImageEnabled: Bool {
        defaults.object(forKey: Self.realtimeImageKey) as? Bool ?? false
    }

    public func setRealtimeImageEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: Self.realtimeImageKey)
    }

    public func recordCompletedTurn() -> Int? {
        let next = min(defaults.integer(forKey: Self.completedTurnCountKey) + 1, Self.completedTurnCountCap)
        defaults.set(next, forKey: Self.completedTurnCountKey)
        return next
    }

    public var tourSeen: Bool {
        defaults.bool(forKey: Self.tourSeenKey)
    }

    public func markTourSeen() {
        defaults.set(true, forKey: Self.tourSeenKey)
    }

    public var choicesHintSeen: Bool {
        defaults.bool(forKey: Self.choicesHintSeenKey)
    }

    public func markChoicesHintSeen() {
        defaults.set(true, forKey: Self.choicesHintSeenKey)
    }
}
