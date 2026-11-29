import Foundation
import ManyakCommon

/// Keychain 항목 하나에 JSON으로 두는 토큰 쌍과 만료 스냅샷입니다.
///
/// JSON 키는 출시 뒤 바꾸지 않습니다. 바꾸면 기존 설치의 항목을 손상으로 읽어 모두 다시 로그인합니다.
struct StoredTokens: Codable, Sendable, Equatable {
    let accessToken: String
    let refreshToken: String
    /// 받은 시각부터 access 토큰이 만료될 때까지의 초입니다.
    let expiresIn: Int64
    /// 받은 시각의 벽시계 값(1970년 기준 초)입니다.
    let receivedAt: TimeInterval
}

/// 로그인, 가입 완료와 재발급이 함께 쓰는 서버 토큰 응답입니다.
struct IssuedTokens: Decodable, Sendable, Equatable {
    let accessToken: String
    let refreshToken: String
    let expiresIn: Int64
    /// 이번 요청으로 계정이 새로 생겼는지입니다. 재발급은 항상 거짓입니다.
    let isNewUser: Bool

    init(accessToken: String, refreshToken: String, expiresIn: Int64, isNewUser: Bool = false) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.expiresIn = expiresIn
        self.isNewUser = isNewUser
    }
}

/// 이 프로세스가 알고 있는 토큰입니다. 이 프로세스에서 받았으면 받은 시각의 단조 시계 값도 있습니다.
struct LoadedTokens: Sendable, Equatable {
    let stored: StoredTokens
    let receivedAtContinuous: ContinuousClock.Instant?

    /// 재발급 여유입니다. 만료 직전 토큰이 요청 도중 만료되지 않게 합니다.
    static let refreshMargin: Duration = .seconds(60)

    /// 만료까지 여유보다 적게 남았는지입니다.
    ///
    /// 벽시계 경과와 같은 프로세스의 단조 시계 경과 가운데 큰 값을 씁니다. 벽시계 경과가 음수이면 기기 시각을
    /// 되돌린 것이라 만료로 봅니다. 판정이 틀려도 결과는 401 한 번과 재발급이라 부팅 식별 값을 저장하지 않습니다.
    func needsRefresh(now: Date, continuousNow: ContinuousClock.Instant) -> Bool {
        let wallElapsed = now.timeIntervalSince1970 - stored.receivedAt
        guard wallElapsed >= 0 else { return true }
        var elapsed = Duration.seconds(wallElapsed)
        if let receivedAtContinuous {
            elapsed = max(elapsed, receivedAtContinuous.duration(to: continuousNow))
        }
        return elapsed + Self.refreshMargin >= .seconds(stored.expiresIn)
    }

    func needsRefresh(clock: any AppClock) -> Bool {
        needsRefresh(now: clock.now(), continuousNow: clock.continuousNow())
    }
}
