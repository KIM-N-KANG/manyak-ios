import CoreGraphics
import Testing

@testable import ManyakChat

@Suite("대화 끝 빈 공간과 스크롤 위치")
struct ChatScrollAnchorTests {
    @Test("보내면 앵커 항목과 빈 공간이 한 화면을 채우고, 응답이 자라는 만큼 빈 공간이 줄어 0에서 멈춘다")
    func anchorFillsOneScreen() {
        var pad = ChatAnchorPad()
        pad.anchor("generation", visibleHeight: 600, tailHeight: 0)
        #expect(pad.height == 600)
        pad.fit(visibleHeight: 600, tailHeight: 150)
        #expect(pad.height == 450)
        pad.fit(visibleHeight: 600, tailHeight: 500)
        #expect(pad.height == 100)
        pad.fit(visibleHeight: 600, tailHeight: 900)
        #expect(pad.height == 0)
    }

    @Test("앵커 중에 키보드로 보이는 높이가 줄면 빈 공간도 그만큼 줄인다")
    func anchorFollowsVisibleHeight() {
        var pad = ChatAnchorPad()
        pad.anchor("turn-3", visibleHeight: 600, tailHeight: 200)
        pad.fit(visibleHeight: 300, tailHeight: 200)
        #expect(pad.height == 100)
    }

    @Test("앵커가 없으면 맞추지 않고, 앵커 중에는 화면 밖 빈 공간을 걷지 않는다")
    func fitAndReclaimNeedTheirPhase() {
        var pad = ChatAnchorPad()
        pad.fit(visibleHeight: 600, tailHeight: 100)
        #expect(pad.height == 0)
        pad.anchor("generation", visibleHeight: 600, tailHeight: 100)
        pad.reclaim(visiblePadHeight: 0)
        #expect(pad.height == 500)
    }

    @Test("생성이 끝나면 빈 공간을 늘리지 않고 화면 밖으로 나간 부분만 걷는다")
    func releaseReclaimsOnlyOffscreen() {
        var pad = ChatAnchorPad()
        pad.anchor("generation", visibleHeight: 600, tailHeight: 200)
        pad.release(keepsSpace: true)
        #expect(pad.anchoredItem == nil)
        #expect(pad.height == 400)
        // 다 보이면 그대로 둡니다.
        pad.reclaim(visiblePadHeight: 400)
        #expect(pad.height == 400)
        // 위로 올려 아래 120만 화면 밖으로 나갔습니다.
        pad.reclaim(visiblePadHeight: 280)
        #expect(pad.height == 280)
        // 다시 내려와도 늘리지 않습니다.
        pad.reclaim(visiblePadHeight: 600)
        #expect(pad.height == 280)
        pad.reclaim(visiblePadHeight: 0)
        #expect(pad.height == 0)
    }

    @Test("응답 없이 끝나면 깔아 둔 빈 공간을 바로 걷는다")
    func releaseWithoutResponseCollapses() {
        var pad = ChatAnchorPad()
        pad.anchor("generation", visibleHeight: 600, tailHeight: 0)
        pad.release(keepsSpace: false)
        #expect(pad.anchoredItem == nil)
        #expect(pad.height == 0)
    }

    /// 헤더 110 아래로 600이 보이는 대화입니다. 맨 위 위치는 -110, 내용이 2000이면 끝 위치는 2000 - 600 - 110 = 1290입니다.
    private func frame(offset: CGFloat, visible: CGFloat = 600, content: CGFloat = 2000) -> ChatScrollFrame {
        ChatScrollFrame(offsetY: offset, visibleHeight: visible, contentHeight: content, topInset: 110)
    }

    @Test("끝 위치는 마지막 항목 아래 끝을 보이는 영역 아래 끝에 두고, 내용이 짧으면 맨 위다")
    func scrollYAtEnd() {
        // 끝 빈 공간 32를 뺀 1968이 아래 끝에 오도록 맨 위 1368이 보입니다. 이 값으로 옮긴 뒤에는 내려갈 본문이 없습니다.
        #expect(frame(offset: 0).scrollYAtEnd(pad: 32) == 1368)
        #expect(!frame(offset: 1368 - 110).hasContentBelow(pad: 32))
        #expect(frame(offset: 0, content: 300).scrollYAtEnd(pad: 32) == 0)
    }

    @Test("보이는 영역 아래에 빈 공간만 남았으면 내려갈 본문이 없다")
    func hasContentBelow() {
        // 보이는 영역 아래 끝은 1000 + 110 + 600 = 1710입니다.
        #expect(frame(offset: 1000).hasContentBelow(pad: 200))
        #expect(!frame(offset: 1000).hasContentBelow(pad: 300))
        #expect(!frame(offset: 1000).hasContentBelow(pad: 289.5))
        #expect(frame(offset: -110).hasContentBelow(pad: 0))
    }

    @Test("내용 끝 빈 공간 가운데 보이는 높이만 센다")
    func visiblePadHeight() {
        // 끝에서 보이는 아래 끝은 1290 + 110 + 600 = 2000이고 빈 공간 300은 1700부터입니다.
        #expect(frame(offset: 1290).visiblePadHeight(pad: 300) == 300)
        #expect(frame(offset: 1090).visiblePadHeight(pad: 300) == 100)
        #expect(frame(offset: 500).visiblePadHeight(pad: 300) == 0)
    }

    @Test("키보드가 올라와 보이는 높이가 줄면 그만큼 내려 아래 끝 줄을 지키고, 내려가면 되돌린다")
    func keepsBottomLineAcrossKeyboard() {
        let closed = frame(offset: 500, content: 3000)
        #expect(frame(offset: 500, visible: 300, content: 3000).scrollYKeepingBottom(after: closed) == 910)
        let opened = frame(offset: 800, visible: 300, content: 3000)
        #expect(frame(offset: 800, content: 3000).scrollYKeepingBottom(after: opened) == 610)
    }

    @Test("아래 끝 줄을 지키는 위치는 맨 위와 끝을 넘지 않는다")
    func keepsBottomLineWithinBounds() {
        // 끝에 있었으면 새 끝(2000 - 300 - 110 = 1590)으로 갑니다.
        #expect(frame(offset: 1290, visible: 300).scrollYKeepingBottom(after: frame(offset: 1290)) == 1700)
        let short = frame(offset: -110, content: 300)
        #expect(frame(offset: -110, visible: 300, content: 300).scrollYKeepingBottom(after: short) == 0)
    }
}
