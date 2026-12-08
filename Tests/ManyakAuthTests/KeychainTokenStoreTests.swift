import Foundation
import Security
import Testing

@testable import ManyakAuth

// 패키지 단위 테스트는 앱 권한(entitlement) 없이 실행돼 Keychain이 errSecMissingEntitlement를 돌려줍니다.
// 그런 환경에서는 건너뛰고, Keychain을 쓸 수 있는 실행 환경에서만 실제 항목으로 확인합니다.
private let isKeychainAvailable: Bool = {
    let query: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "app.manyak.auth.tests.probe",
    ]
    return SecItemCopyMatching(query as CFDictionary, nil) != errSecMissingEntitlement
}()

@Suite("Keychain 토큰 항목", .enabled(if: isKeychainAvailable, "이 실행 환경에는 Keychain 접근 권한이 없습니다"))
struct KeychainTokenStoreTests {
    private let service = "app.manyak.auth.tests.\(UUID().uuidString)"
    private let tokens = StoredTokens(
        accessToken: "access",
        refreshToken: "refresh",
        expiresIn: 1800,
        receivedAt: 1_800_000_000.5
    )

    @Test("항목이 없으면 없음, 쓰면 같은 값을 읽고 지우면 다시 없음이며 두 번 지워도 성공이다")
    func roundTrip() {
        let store = KeychainTokenStore(service: service)
        #expect(store.read() == .absent)

        #expect(store.write(tokens))
        #expect(store.read() == .available(tokens))

        let replaced = StoredTokens(accessToken: "a2", refreshToken: "r2", expiresIn: 60, receivedAt: 1)
        #expect(store.write(replaced))
        #expect(store.read() == .available(replaced))

        #expect(store.delete())
        #expect(store.read() == .absent)
        #expect(store.delete())
    }

    @Test("기기 전용, 첫 잠금 해제 뒤 접근, iCloud 동기화 제외로 저장한다")
    func storesDeviceOnlyItem() throws {
        let store = KeychainTokenStore(service: service)
        defer { _ = store.delete() }
        #expect(store.write(tokens))

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: KeychainTokenStore.account,
            kSecReturnAttributes as String: true,
        ]
        var result: CFTypeRef?
        #expect(SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess)
        let attributes = try #require(result as? [String: Any])
        #expect(
            attributes[kSecAttrAccessible as String] as? String == kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
                as String
        )
        #expect(attributes[kSecAttrSynchronizable as String] as? Bool != true)
    }

    @Test("내용을 해석할 수 없으면 손상이다")
    func reportsCorruptItem() {
        let store = KeychainTokenStore(service: service)
        defer { _ = store.delete() }
        let item: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: KeychainTokenStore.account,
            kSecValueData as String: Data("not json".utf8),
        ]
        #expect(SecItemAdd(item as CFDictionary, nil) == errSecSuccess)

        #expect(store.read() == .corrupt)
    }
}
