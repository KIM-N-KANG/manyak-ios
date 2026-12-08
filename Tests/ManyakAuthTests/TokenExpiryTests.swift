import Foundation
import Testing

@testable import ManyakAuth

@Suite("access 토큰 만료 판정")
struct TokenExpiryTests {
    private let receivedAt = Date(timeIntervalSince1970: 1_800_000_000)
    private let anchor = ContinuousClock.now

    private func tokens(anchor: ContinuousClock.Instant?) -> LoadedTokens {
        LoadedTokens(
            stored: StoredTokens(
                accessToken: "access",
                refreshToken: "refresh",
                expiresIn: 1800,
                receivedAt: receivedAt.timeIntervalSince1970
            ),
            receivedAtContinuous: anchor
        )
    }

    @Test("만료까지 60초보다 많이 남으면 그대로 쓰고 60초 이하면 재발급한다")
    func refreshesWithinMargin() {
        let loaded = tokens(anchor: anchor)

        #expect(!loaded.needsRefresh(now: receivedAt + 1739, continuousNow: anchor + .seconds(1739)))
        #expect(loaded.needsRefresh(now: receivedAt + 1740, continuousNow: anchor + .seconds(1740)))
    }

    @Test("기기 시각을 받은 시각보다 앞으로 되돌리면 만료로 본다")
    func treatsNegativeWallElapsedAsExpired() {
        #expect(tokens(anchor: anchor).needsRefresh(now: receivedAt - 1, continuousNow: anchor + .seconds(1)))
    }

    @Test("같은 프로세스에서는 벽시계와 단조 시계 경과 가운데 큰 값을 쓴다")
    func usesLargerElapsedInSameProcess() {
        let loaded = tokens(anchor: anchor)

        #expect(loaded.needsRefresh(now: receivedAt + 10, continuousNow: anchor + .seconds(1750)))
        #expect(loaded.needsRefresh(now: receivedAt + 1750, continuousNow: anchor + .seconds(10)))
    }

    @Test("프로세스를 새로 시작했으면 벽시계 경과만 쓴다")
    func usesWallClockAfterRelaunch() {
        #expect(!tokens(anchor: nil).needsRefresh(now: receivedAt + 10, continuousNow: anchor + .seconds(1750)))
    }
}
