import Foundation
import Testing

@testable import ManyakChat

@Suite("실시간 이미지 대기 무대의 안무")
struct ChatRealtimeImageChoreographyTests {
    private typealias Choreography = ChatRealtimeImageChoreography

    private struct Stroke {
        let cue: ChatRealtimeImageCue
        let act: ChatRealtimeImageAct
        let path: StageBrushPath
    }

    /// 준비 막과 한 바퀴, 그리고 다음 바퀴로 넘어가는 이음매까지 봅니다.
    private let span = Choreography.introMillis + Choreography.loopMillis + 1000

    private let strokes = [
        Stroke(cue: .window, act: .sketch, path: Choreography.window),
        Stroke(cue: .mullionV, act: .sketch, path: Choreography.mullionV),
        Stroke(cue: .mullionH, act: .sketch, path: Choreography.mullionH),
        Stroke(cue: .outline, act: .sketch, path: Choreography.outline),
        Stroke(cue: .night, act: .wash, path: Choreography.night),
        Stroke(cue: .hair, act: .figure, path: Choreography.hair),
        Stroke(cue: .face, act: .figure, path: Choreography.face),
        Stroke(cue: .eye, act: .figure, path: Choreography.eye),
        Stroke(cue: .beam, act: .finish, path: Choreography.beam),
        Stroke(cue: .sign, act: .finish, path: Choreography.sign),
    ]

    private func startOf(_ act: ChatRealtimeImageAct, _ cue: ChatRealtimeImageCue) -> Int {
        Choreography.introMillis + Choreography.actStart(act) + Choreography.cueStart(cue)
    }

    private func tipAt(_ time: Int) -> StagePoint {
        let pose = Choreography.moment(at: time).pose
        return StagePoint(x: pose.x, y: pose.y)
            + Choreography.brushTipOffset(
                rotation: pose.rotation,
                scaleX: pose.scaleX,
                scaleY: pose.scaleY,
                brush: pose.brush
            )
    }

    private func turn(_ lhs: Double, _ rhs: Double) -> Double {
        let difference = abs(lhs - rhs).truncatingRemainder(dividingBy: 360)
        return min(difference, 360 - difference)
    }

    /// 1ms 사이에 가장 빠른 점프도 무대 폭의 0.3% 남짓 움직입니다. 그보다 훨씬 큰 차이는 이음매에서 순간이동한
    /// 것입니다. 붓 회전과 누름도 같은 이음매에서 튀지 않아야 합니다.
    @Test("마스코트와 붓은 준비 막과 한 바퀴의 이음매를 포함해 순간이동하지 않는다")
    func neverTeleports() {
        var previous = Choreography.moment(at: 0).pose
        for time in 1...span {
            let pose = Choreography.moment(at: time).pose
            let jump = max(abs(pose.x - previous.x), abs(pose.y - previous.y))
            #expect(jump < 0.025, "t=\(time) jumped \(jump)")
            #expect(turn(pose.rotation, previous.rotation) < 5, "t=\(time) spun")
            #expect(turn(pose.brush, previous.brush) < 5, "t=\(time) brush")
            #expect(abs(pose.press - previous.press) < 0.2, "t=\(time) press")
            previous = pose
        }
    }

    @Test("마스코트는 무대 안에 머문다")
    func staysOnStage() {
        for time in stride(from: 0, to: span, by: 4) {
            let pose = Choreography.moment(at: time).pose
            let halfWidth = Choreography.mascotHalfWidth * pose.scaleX
            #expect(pose.x - halfWidth >= -0.001, "t=\(time) left")
            #expect(pose.x + halfWidth <= 1.001, "t=\(time) right")
            #expect(pose.y - Choreography.mascotHeight * pose.scaleY >= -0.001, "t=\(time) top")
            #expect(pose.y <= Choreography.stageHeight, "t=\(time) bottom")
        }
    }

    @Test("준비 막은 한 번만 하고 밑그림부터 종이 넘기기까지 반복한다")
    func gearsUpOnceThenLoops() {
        let start = Choreography.moment(at: 0).pose
        #expect(abs(start.x - Choreography.home.x) < 0.0001)
        #expect(abs(start.y - Choreography.home.y) < 0.0001)

        var order: [ChatRealtimeImageAct] = []
        for time in stride(from: 0, to: span, by: 50) {
            let act = Choreography.moment(at: time).act
            if order.last != act { order.append(act) }
        }
        #expect(order == ChatRealtimeImageAct.allCases + [.sketch])
    }

    @Test("긋는 동안 기울어진 붓의 털 끝이 붓길 위에 있다")
    func brushTipStaysOnStroke() {
        for stroke in strokes {
            let start = startOf(stroke.act, stroke.cue)
            let millis = Choreography.cueMillis(stroke.cue)
            for fraction in [0.0, 0.3, 0.6, 1.0] {
                let time = start + Int(fraction * Double(millis - 1))
                let target = Choreography.onPaper(stroke.path.at(Double(time - start) / Double(millis)))
                let tip = tipAt(time)
                #expect(abs(target.x - tip.x) < 0.0001, "\(stroke.cue) fraction=\(fraction) x")
                #expect(abs(target.y - tip.y) < 0.0001, "\(stroke.cue) fraction=\(fraction) y")
            }
        }
    }

    /// 정신없지 않게 붓끝이 천천히 움직여야 합니다. 붓길 길이(격자 칸)를 긋는 시간으로 나눈 평균 속도를 봅니다.
    @Test("모든 획은 초당 160칸보다 느리게 긋는다")
    func strokesAreSlow() {
        for stroke in strokes {
            #expect(stroke.path.total / Double(Choreography.cueMillis(stroke.cue)) * 1000 < 160, "\(stroke.cue)")
        }
    }

    @Test("긋는 동안 붓털이 끌리고 밑칠하는 동안 눌린다")
    func bristlesDragAndPress() {
        let window = Choreography.moment(at: startOf(.sketch, .window) + 165).pose
        let night = Choreography.moment(at: startOf(.wash, .night) + Choreography.cueMillis(.night) / 2).pose
        #expect(abs(window.brush) > 5)
        #expect(night.press > 0.5)
    }

    /// 붓털 끝 옆의 붓털이 물그릇 몸통에 가려지지 않도록 붓털 두께만큼 넓게 봅니다.
    @Test("붓은 헹구는 동안에만 물그릇에 잠긴다")
    func brushDipsOnlyWhileRinsing() {
        let rinses: [Range<Int>] = [
            (ChatRealtimeImageAct.relief, ChatRealtimeImageCue.rinse1),
            (.daydream, .rinse2),
            (.pageTurn, .rinse3),
        ]
        .map { act, cue in
            let start = Choreography.actStart(act) + Choreography.cueStart(cue)
            return start..<(start + Choreography.cueMillis(cue))
        }
        var dipped = 0
        for time in stride(from: 0, to: span, by: 2) {
            let tip = tipAt(time)
            let inBowl =
                abs(tip.x - Choreography.bowlX) < Choreography.bowlHalfWidth + 0.004 && tip.y > Choreography.bowlRim
            guard inBowl else { continue }
            dipped += 1
            let lap = (time - Choreography.introMillis) % Choreography.loopMillis
            #expect(time >= Choreography.introMillis && rinses.contains { $0.contains(lap) }, "t=\(time)")
        }
        #expect(dipped > 0)
    }

    @Test("모든 cue는 동작에 붙어 있다")
    func everyCueBelongsToMove() {
        for cue in ChatRealtimeImageCue.allCases {
            #expect(Choreography.cueMillis(cue) > 0, "\(cue)")
        }
    }

    /// 실시간 이미지 응답은 약 15초 걸립니다. 준비 막을 포함해 그 순간에 사인을 마쳐 그림 한 장이 끝을 맺습니다.
    @Test("15초에 사인을 마치고 16초 남짓에 한 바퀴를 돈다")
    func signsAtFifteenSeconds() {
        let signed = startOf(.finish, .sign) + Choreography.cueMillis(.sign)
        #expect(signed == Choreography.finishMillis)
        #expect(abs(signed - 15_000) <= 50)
        #expect(Choreography.introMillis == 1300)
        #expect((16_000...17_000).contains(Choreography.loopMillis))
    }

    @Test("앞 층은 남고 뒤 층은 기다린다")
    func earlierLayersStayLaterLayersWait() {
        #expect(Choreography.painted(.window, act: .gearUp, actMillis: 500) == -.infinity)
        #expect(Choreography.painted(.night, act: .sketch, actMillis: 500) == -.infinity)
        #expect(Choreography.painted(.night, act: .figure, actMillis: 0) == .infinity)
        #expect(Choreography.painted(.sign, act: .pageTurn, actMillis: 0) == .infinity)
        let hair = Choreography.painted(.hair, act: .figure, actMillis: Choreography.cueStart(.hair) + 40)
        #expect(abs(hair - 40) < 0.0001)
    }

    @Test("헹굴 때마다 물감이 바뀌고 종이를 넘기면 연필 회색으로 돌아온다")
    func paintChangesAtEachRinse() {
        let rinse1Done = Choreography.cueStart(.rinse1) + Choreography.cueMillis(.rinse1)
        let rinse3Done = Choreography.cueStart(.rinse3) + Choreography.cueMillis(.rinse3)
        #expect(Choreography.paint(.sketch, actMillis: 0) == .pencil)
        #expect(Choreography.paint(.relief, actMillis: 0) == .pencil)
        #expect(Choreography.paint(.relief, actMillis: rinse1Done) == .gray)
        #expect(Choreography.paint(.figure, actMillis: 0) == .gray)
        #expect(Choreography.paint(.finish, actMillis: 0) == .green)
        #expect(Choreography.paint(.pageTurn, actMillis: rinse3Done) == .pencil)
        #expect(Choreography.paint(.gearUp, actMillis: 0) == .pencil)
    }
}
