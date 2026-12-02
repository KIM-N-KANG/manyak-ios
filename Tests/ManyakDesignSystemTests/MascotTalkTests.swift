import Testing

@testable import ManyakDesignSystem

@Suite("말하는 마스코트 안무")
struct MascotTalkTests {
    @Test("처음 자세는 발끝이 제자리이고 기울지 않으며 5초마다 되풀이한다")
    func firstPoseAndLoop() {
        let first = MascotTalk.pose(at: 0)
        #expect(first.x == MascotTalk.home.x)
        #expect(first.y == MascotTalk.home.y)
        #expect(first.rotationDegrees == 0)
        #expect(first.eyes == .round)
        #expect(MascotTalk.pose(at: MascotTalk.cycleMillis) == first)
        #expect(MascotTalk.pose(at: 2_700) == MascotTalk.pose(at: 2_700 + MascotTalk.cycleMillis * 3))
    }

    @Test("말하는 동안 몸은 프로필 폭 3.5%까지만 뜨고 좌우 3도까지만 기울며 두 번째 말하기는 웃는 눈이다")
    func talkBounds() {
        let poses = stride(from: 0, to: MascotTalk.cycleMillis, by: 10).map(MascotTalk.pose(at:))
        let lowest = MascotTalk.home.y - MascotTalk.hop
        #expect(poses.allSatisfy { $0.y >= lowest - 1e-9 && $0.y <= MascotTalk.home.y + 1e-9 })
        #expect(poses.allSatisfy { abs($0.rotationDegrees) <= 3 + 1e-9 })
        #expect(MascotTalk.pose(at: 1_800 + 900 + 100).eyes == .smile)
        #expect(MascotTalk.pose(at: 1_800 + 100).look == .zero)
    }

    @Test("눈은 2.9초마다 0.14초 동안 감았다 뜬다")
    func blink() {
        #expect(MascotTalk.blinkOpenness(at: 0) == 1)
        #expect(MascotTalk.blinkOpenness(at: 2_759) == 1)
        #expect(abs(MascotTalk.blinkOpenness(at: 2_830) - 0.1) < 1e-9)
        #expect(MascotTalk.blinkOpenness(at: 2_900) == 1)
    }
}
