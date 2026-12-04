import Foundation
import Testing

@testable import ManyakCreate

struct MethodArtTimelineTests {
    private let simple = SimpleArtTimeline(picks: [0, 2, 5], chipCount: 6, tabCount: 3, wordCounts: [11, 12])

    @Test("간편 제작 한 바퀴는 Android 박자를 이은 10,820ms다") func simpleLoop() {
        #expect(simple.loopMillis == 10_820)
    }

    @Test("간편 제작은 세 번째 칩을 누른 뒤 키워드 단계가 빠지고 스토리라인을 쓴다") func simpleOrder() {
        // 칩 하나를 누르는 데 750ms이고 마지막 칩은 2,250ms에 켜지기 시작합니다.
        #expect(simple.chipOn[5].value(at: 2_249) == 0)
        #expect(simple.chipOn[5].value(at: 2_450) == 1)
        #expect(simple.keywordGone[0].value(at: 2_700) == 0)
        #expect(simple.keywordGone[0].value(at: 2_980) == 1)
        #expect(simple.writing(at: 2_999) == nil)
        #expect(simple.writing(at: 3_000)?.storyline == 0)
        #expect(simple.writing(at: 6_900)?.storyline == 1)
        #expect(simple.writing(at: 10_400) == nil)
    }

    @Test("동작 줄이기 장면은 첫 스토리라인을 다 쓴 스토리라인 단계다") func simpleStill() {
        let still = simple.stillMillis
        #expect(simple.keywordGone[2].value(at: still) == 1)
        #expect(simple.storylineAlpha[2].value(at: still) == 1)
        #expect(simple.touchAlpha.value(at: still) == 0)
        let elapsed = simple.writing(at: still)?.elapsed ?? 0
        #expect(elapsed >= ArtWords.totalMillis(words: 11))
    }

    @Test("새 전환은 그 순간의 값에서 출발한다") func trackInterrupts() {
        var track = ArtTrack(0)
        track.go(1, at: 0, millis: 100, .linear)
        track.go(0, at: 50, millis: 100, .linear)
        #expect(abs(track.value(at: 50) - 0.5) < 1e-9)
        #expect(abs(track.value(at: 100) - 0.25) < 1e-9)
        #expect(track.value(at: 150) == 0)
    }

    @Test("곡선은 양 끝이 0과 1이고 spring은 한 번 넘친다") func curves() {
        #expect(ArtCurve.easeOut(0) == 0)
        #expect(ArtCurve.easeOut(1) == 1)
        #expect(ArtCurve.spring(0.6) > 1)
    }

    @Test("일반 제작은 네 칸을 차례로 채우고 다 채운 장면에 멈춘다") func general() {
        let timeline = GeneralArtTimeline(texts: ["노선도에 없는 역", "막차"], popCounts: [3, 2])
        #expect(timeline.active.count == 4)
        let still = timeline.stillMillis
        #expect(timeline.typings[0].typedCount(at: still) == 9)
        #expect(!timeline.typings[1].caretVisible(at: still))
        #expect(timeline.pops[1].fade[1].value(at: still) == 1)
        #expect(timeline.formAlpha.value(at: still) == 1)
        #expect(timeline.loopMillis > still)
    }
}
