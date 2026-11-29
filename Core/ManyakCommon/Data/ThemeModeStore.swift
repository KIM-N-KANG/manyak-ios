import Foundation
import Synchronization

/// 테마 선택을 기기 suite에 두는 저장소입니다. 앱에 하나만 만들어 마이 화면과 앱 적용이 같은 인스턴스를 씁니다.
///
/// 첫 화면을 그리기 전에 읽어야 해서 기다림 없이 읽습니다.
public final class ThemeModeStore: ThemeModeAccess, @unchecked Sendable {
    /// 출시 뒤에는 바꾸지 않습니다. 바꾸면 이전 선택을 읽지 못합니다.
    public static let key = "theme_mode"

    // UserDefaults는 문서상 여러 스레드에서 써도 안전하지만 SDK가 Sendable로 표시하지 않습니다.
    // 생성 뒤 바꾸지 않는 참조이고 구독자 목록은 Mutex로 감쌉니다.
    private let defaults: UserDefaults
    private let observers = Mutex<[UUID: AsyncStream<ThemeMode>.Continuation]>([:])

    public init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    public var themeMode: ThemeMode {
        defaults.string(forKey: Self.key).flatMap(ThemeMode.init(rawValue:)) ?? .system
    }

    public func setThemeMode(_ mode: ThemeMode) {
        defaults.set(mode.rawValue, forKey: Self.key)
        for continuation in observers.withLock({ Array($0.values) }) {
            continuation.yield(mode)
        }
    }

    public func themeModes() -> AsyncStream<ThemeMode> {
        let (stream, continuation) = AsyncStream.makeStream(of: ThemeMode.self, bufferingPolicy: .bufferingNewest(1))
        let id = UUID()
        observers.withLock { $0[id] = continuation }
        continuation.onTermination = { [weak self] _ in
            self?.observers.withLock { _ = $0.removeValue(forKey: id) }
        }
        continuation.yield(themeMode)
        return stream
    }
}
