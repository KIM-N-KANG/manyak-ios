import Foundation
import Testing

@testable import ManyakCommon

@Suite("테마 선택 저장")
struct ThemeModeStoreTests {
    private let suiteName = "test.theme.\(UUID())"

    private func makeDefaults() throws -> UserDefaults {
        try #require(UserDefaults(suiteName: suiteName))
    }

    @Test("저장한 값과 키는 Android와 같은 이름이고 바꾸지 않는다")
    func storedNamesAreStable() {
        #expect(ThemeModeStore.key == "theme_mode")
        #expect(ThemeMode.allCases.map(\.rawValue) == ["SYSTEM", "LIGHT", "DARK"])
    }

    @Test("저장한 적이 없거나 모르는 값이면 시스템 설정이다")
    func defaultsToSystem() throws {
        let defaults = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = ThemeModeStore(defaults: defaults)
        #expect(store.themeMode == .system)

        defaults.set("SEPIA", forKey: ThemeModeStore.key)
        #expect(store.themeMode == .system)
    }

    @Test("시스템 설정, 라이트, 다크 순서로 돈다")
    func cyclesInOrder() {
        #expect(ThemeMode.system.next == .light)
        #expect(ThemeMode.light.next == .dark)
        #expect(ThemeMode.dark.next == .system)
    }

    @Test("바꾼 선택은 새 저장소 인스턴스에서도 읽힌다")
    func persistsAcrossInstances() throws {
        let defaults = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        ThemeModeStore(defaults: defaults).setThemeMode(.dark)

        #expect(ThemeModeStore(defaults: defaults).themeMode == .dark)
    }

    @Test("구독하면 지금 선택을 먼저 받고 바뀔 때마다 받는다", .timeLimit(.minutes(1)))
    func streamsCurrentThenChanges() async throws {
        let defaults = try makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = ThemeModeStore(defaults: defaults)
        store.setThemeMode(.light)

        var iterator = store.themeModes().makeAsyncIterator()
        #expect(await iterator.next() == .light)
        store.setThemeMode(.dark)
        #expect(await iterator.next() == .dark)
    }

    @Test("회원 suite 정리는 기기 suite의 테마 선택을 지우지 않는다")
    func survivesMemberCleanup() async throws {
        let deviceName = "test.device.\(UUID())"
        let memberName = "test.member.\(UUID())"
        let suites = try #require(UserDefaultsSuites(deviceSuiteName: deviceName, memberSuiteName: memberName))
        defer {
            suites.device.removePersistentDomain(forName: deviceName)
            suites.member.removePersistentDomain(forName: memberName)
        }
        ThemeModeStore(defaults: suites.device).setThemeMode(.dark)

        #expect(await suites.memberCleanup.clearUserData())
        #expect(ThemeModeStore(defaults: suites.device).themeMode == .dark)
    }
}
