import Foundation
import Synchronization

/// 토큰의 기준 저장소입니다. Keychain 항목과 이 프로세스가 아는 값을 함께 둡니다.
///
/// 앱 조립 객체가 하나만 만들어 토큰 포트, 시작 판정과 종료 정리에 같은 인스턴스를 넘깁니다.
/// 토큰 값은 이 타입과 `ManyakAuth`의 Data 안에서만 다루고 화면, 로그와 분석에 넘기지 않습니다.
public final class SessionTokenVault: Sendable {
    private enum Memory: Sendable {
        /// 아직 Keychain을 읽지 않았습니다.
        case unread
        /// 마지막으로 읽거나 쓴 값입니다. `nil`은 항목이 없다는 뜻입니다.
        case loaded(LoadedTokens?)
        /// 서버가 발급한 토큰을 저장하지 못했습니다. Keychain에 남은 이전 토큰은 쓰지 않고
        /// 종료 정리가 서버 로그아웃에 쓸 새 refresh 토큰만 둡니다.
        case abandoned(refreshToken: String)
    }

    private let storage: any TokenStorage
    private let memory = Mutex(Memory.unread)

    public convenience init() {
        self.init(storage: KeychainTokenStore())
    }

    init(storage: any TokenStorage) {
        self.storage = storage
    }

    /// 쓸 수 있는 토큰을 읽습니다. 손상과 읽기 실패는 기억하지 않아 다음 읽기에서 Keychain을 다시 봅니다.
    func read() -> VaultRead {
        memory.withLock { memory in
            switch memory {
            case .loaded(let tokens):
                return tokens.map(VaultRead.available) ?? .absent
            case .abandoned:
                return .absent
            case .unread:
                switch storage.read() {
                case .absent:
                    memory = .loaded(nil)
                    return .absent
                case .available(let stored):
                    let tokens = LoadedTokens(stored: stored, receivedAtContinuous: nil)
                    memory = .loaded(tokens)
                    return .available(tokens)
                case .corrupt:
                    return .corrupt
                case .unreadable:
                    return .unreadable
                }
            }
        }
    }

    /// 서버가 발급한 토큰을 저장합니다. 실패하면 이전 토큰도 쓰지 않습니다.
    /// 서버 회전은 이미 끝나 이전 refresh 토큰을 다시 내면 재사용으로 세션 전체가 폐기되기 때문입니다.
    func store(_ issued: IssuedTokens, receivedAt: Date, receivedAtContinuous: ContinuousClock.Instant) -> Bool {
        let stored = StoredTokens(
            accessToken: issued.accessToken,
            refreshToken: issued.refreshToken,
            expiresIn: issued.expiresIn,
            receivedAt: receivedAt.timeIntervalSince1970
        )
        return memory.withLock { memory in
            guard storage.write(stored) else {
                memory = .abandoned(refreshToken: issued.refreshToken)
                return false
            }
            memory = .loaded(LoadedTokens(stored: stored, receivedAtContinuous: receivedAtContinuous))
            return true
        }
    }

    /// 서버 로그아웃에 쓸 refresh 토큰입니다. 저장하지 못한 새 토큰이 있으면 그 값, 없으면 저장된 값입니다.
    /// 토큰 값을 `ManyakAuth` 밖에 넘기지 않으므로 서버 로그아웃 요청도 이 타깃 안에서 보냅니다.
    func refreshTokenForServerLogout() -> String? {
        if case .abandoned(let refreshToken) = memory.withLock({ $0 }) { return refreshToken }
        if case .available(let tokens) = read() { return tokens.stored.refreshToken }
        return nil
    }

    /// Keychain 항목과 이 프로세스의 값을 지웁니다. 항목이 없어도 성공이며 여러 번 불러도 결과가 같습니다.
    public func clear() -> Bool {
        memory.withLock { memory in
            guard storage.delete() else { return false }
            memory = .loaded(nil)
            return true
        }
    }
}

enum VaultRead: Sendable, Equatable {
    case absent
    case available(LoadedTokens)
    case corrupt
    case unreadable
}
