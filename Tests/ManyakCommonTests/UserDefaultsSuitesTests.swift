import Foundation
import Testing

@testable import ManyakCommon

@Suite("UserDefaults 기기 suite와 회원 suite")
struct UserDefaultsSuitesTests {
    private let deviceName = "test.device.\(UUID())"
    private let memberName = "test.member.\(UUID())"

    @Test("앱이 쓰는 suite 이름은 바꾸지 않는다")
    func suiteNamesAreStable() {
        #expect(UserDefaultsSuites.deviceSuiteName == "app.manyak.device")
        #expect(UserDefaultsSuites.memberSuiteName == "app.manyak.member")
    }

    @Test("회원 suite 정리는 회원 값만 모두 지우고 기기 값은 남긴다")
    func memberCleanupKeepsDeviceValues() async throws {
        let suites = try #require(UserDefaultsSuites(deviceSuiteName: deviceName, memberSuiteName: memberName))
        defer { suites.device.removePersistentDomain(forName: deviceName) }
        suites.device.set("dark", forKey: "theme")
        suites.member.set(true, forKey: "invite_pending")
        suites.member.set("cached", forKey: "profile")

        let cleared = await suites.memberCleanup.clearUserData()

        #expect(cleared)
        #expect(suites.member.object(forKey: "invite_pending") == nil)
        #expect(suites.member.object(forKey: "profile") == nil)
        #expect(suites.device.string(forKey: "theme") == "dark")
    }

    @Test("회원 suite 정리는 여러 번 불러도 성공한다")
    func memberCleanupIsIdempotent() async throws {
        let suites = try #require(UserDefaultsSuites(deviceSuiteName: deviceName, memberSuiteName: memberName))

        #expect(await suites.memberCleanup.clearUserData())
        #expect(await suites.memberCleanup.clearUserData())
    }
}
