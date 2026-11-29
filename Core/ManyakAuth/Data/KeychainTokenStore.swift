import Foundation
import Security

/// 저장된 토큰을 읽은 결과입니다. 손상을 없음으로 뭉개면 이전 회원 데이터를 정리하지 않고 로그인 화면을 엽니다.
enum TokenReadResult: Sendable, Equatable {
    case absent
    case available(StoredTokens)
    /// 항목은 있지만 내용을 해석할 수 없습니다. 다시 읽어도 낫지 않습니다.
    case corrupt
    /// 항목을 읽지 못했습니다. 첫 잠금 해제 전처럼 일시적일 수 있어 그 자리에서 세션을 끝내지 않습니다.
    case unreadable
}

/// 토큰 저장 계약입니다. 테스트는 대역을 넘깁니다.
protocol TokenStorage: Sendable {
    func read() -> TokenReadResult
    /// 항목 하나를 통째로 바꿉니다. 실패하면 이전 내용이 남습니다.
    func write(_ tokens: StoredTokens) -> Bool
    /// 항목을 지웁니다. 항목이 없어도 성공입니다.
    func delete() -> Bool
}

/// Keychain 일반 암호 항목 하나에 토큰을 둡니다.
///
/// 첫 잠금 해제 뒤 이 기기에서만 읽을 수 있고 iCloud 키체인과 기기 백업으로 다른 기기에 옮겨지지 않습니다.
/// 생체 인증이나 기기 암호를 요구하지 않습니다.
struct KeychainTokenStore: TokenStorage {
    /// 항목 식별자는 출시 뒤 바꾸지 않습니다. 바꾸면 기존 설치의 토큰을 찾지 못해 모두 다시 로그인하고
    /// 앱을 지워도 남는 이전 항목이 재설치 판정에서 빠집니다.
    static let defaultService = "app.manyak.auth"
    static let account = "session-tokens"

    private let service: String

    /// 테스트는 다른 `service`를 넘겨 앱 항목과 섞이지 않게 합니다.
    init(service: String = defaultService) {
        self.service = service
    }

    func read() -> TokenReadResult {
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        switch SecItemCopyMatching(query as CFDictionary, &result) {
        case errSecSuccess:
            guard
                let data = result as? Data,
                let tokens = try? JSONDecoder().decode(StoredTokens.self, from: data)
            else { return .corrupt }
            return .available(tokens)
        case errSecItemNotFound:
            return .absent
        default:
            return .unreadable
        }
    }

    func write(_ tokens: StoredTokens) -> Bool {
        guard let data = try? JSONEncoder().encode(tokens) else { return false }
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let updated = SecItemUpdate(baseQuery as CFDictionary, attributes as CFDictionary)
        guard updated == errSecItemNotFound else { return updated == errSecSuccess }
        let item = baseQuery.merging(attributes) { _, new in new }
        return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
    }

    func delete() -> Bool {
        let status = SecItemDelete(baseQuery as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }

    private var baseQuery: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: Self.account,
            kSecAttrSynchronizable as String: false,
        ]
    }
}
