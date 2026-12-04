import Foundation
import ManyakDesignSystem

// 스토리 완성 중 표지에서 마스코트가 연기하는 안무입니다. 키워드를 고르고, 스토리라인을 고르고, 졸다가 에너지 드링크를
// 마시고 원고를 쓴 뒤, 베레모를 쓰고 붓으로 주인공 인물화를 그리고 소품을 하늘로 던지며 뛰어다니는 순서로 제작 과정을
// 따라가고 바쁜 막 사이마다 쉽니다.
//
// 좌표는 표지 폭을 1로 둔 값입니다(3:4라 높이는 4/3). 막은 모두 바닥 가운데(`home`)에서 시작해 같은 자리로 돌아옵니다.
// 인물화의 붓길은 캔버스 폭을 84칸으로 둔 격자의 SVG path 문자열입니다. 웹, Android와 같은 값입니다.

enum CompletingStage {
    static let height = 4.0 / 3.0
    static let mascotSize = 0.24
    static let floor = height - 0.11
    static let mascotHalfWidth = mascotSize * MascotDrawing.widthRatio / 2
    static let mascotHeight = mascotSize * MascotDrawing.heightRatio
    static let wallGap = 0.05
    static let home = CGPoint(x: 0.5, y: floor)
}

/// `interlude`는 막 사이에 숨을 돌리는 쉼입니다.
enum CompletingAct: Equatable {
    case keywords, storyline, energy, typing, painting, bouncing, wallJump, interlude
}

/// 소품이 마스코트의 동작에 맞춰 바뀌는 순간입니다.
enum CompletingCue: Hashable {
    case keyword1, keyword2, keyword3, keywordsLeave
    case storyline1Look, storyline3Look, storylinePick
    case doze, canDrop, canCatch, drink, powerUp
    case typing, typingDone
    case hat, brush, moon, hair, face, blush, scarf, signature, toss
}

struct KeywordChip {
    let left: Double
    let top: Double
    let right: Double
    var standing: CGPoint { CGPoint(x: (left + right) / 2, y: top) }
}

enum CompletingProps {
    // 키워드: 칩을 발판 삼아 아래 줄부터 밟고 올라가며 하나씩 고릅니다.
    static let chipHeight = 0.09
    static let chips = [
        KeywordChip(left: 0.12, top: 0.34, right: 0.44),
        KeywordChip(left: 0.50, top: 0.34, right: 0.88),
        KeywordChip(left: 0.12, top: 0.58, right: 0.58),
        KeywordChip(left: 0.64, top: 0.58, right: 0.88),
        KeywordChip(left: 0.12, top: 0.82, right: 0.36),
        KeywordChip(left: 0.42, top: 0.82, right: 0.70),
        KeywordChip(left: 0.76, top: 0.82, right: 0.88),
    ]
    /// 밟는 순서대로 고르는 칩과 그 순간입니다.
    static let picked: [(index: Int, cue: CompletingCue)] = [(5, .keyword1), (2, .keyword2), (1, .keyword3)]

    // 스토리라인: 세 장을 차례로 올려다보다가 가운데 카드를 머리로 받아 고릅니다.
    static let storylineTop = 0.30
    static let storylineBottom = 0.70
    static let storylineWidth = 0.26
    static let storylineLefts = [0.06, 0.37, 0.68]
    static let pickedStoryline = 1

    // 에너지 드링크: 몸 오른쪽에 쥐는 자리와 마실 때 얼굴 앞으로 드는 자리, 기울기(심벌 viewport 좌표, 도)입니다.
    static let canGrip = CGPoint(x: 64, y: 40)
    static let canSip = CGPoint(x: 42, y: 20)
    static let canSipTilt = -125.0
    static let canCatch = 0.55
    static let canDropFrom = CGPoint(x: CompletingStage.home.x + 0.14, y: -0.12)

    // 타자: 두 줄 7칸과 스페이스 바입니다.
    static let keystrokeMillis = 80
    static let keystrokes = 20
    static let keyColumns = 7
    static let keyCount = keyColumns * 2 + 1

    // 인물화: 이젤 위 세로 캔버스입니다. 격자 한 칸은 표지 폭의 0.6/84입니다.
    static let canvasGrid = 84.0
    static let canvasWidth = 0.6
    static let canvasLeft = 0.2
    static let canvasTop = 0.1
    static let canvasBottom = canvasTop + canvasWidth * 4 / 3

    /// 붓을 집기 전 바닥에 누운 붓의 쥔 자리입니다.
    static let brushOnFloor = CGPoint(x: 0.68, y: CompletingStage.floor - 0.008)
    /// 붓을 낚아채는 순간입니다. 점프의 이 비율에서 붓이 손에 들어옵니다.
    static let brushCatch = 0.65

    static let portraitMoon = CGPoint(x: 58, y: 30)
    static let portraitHair = BrushPath(
        svg: "M53,33 C48,24 34,22 27,30 C22,34 16,33 12,33 C8,33 8,37 12,38 C16,39 19,41 20,45 C15,49 12,51 10,52 "
            + "C7,53 7,57 11,57 C15,57 20,58 23,60 C25,63 28,64 31,65"
    )
    static let portraitFace = BrushPath(
        svg: "M53,33 Q57,37 56,41 L62,48.5 L57,50.5 Q59.5,52.5 57.5,54.5 Q59.5,56.5 57,58 Q58,62 53,63.5 "
            + "Q49,64.5 46,64 L45,76"
    )
    static let portraitBlush = CGPoint(x: 51, y: 55)
    static let portraitScarf = BrushPath(svg: "M60,73 C52,80 41,80 33,76 C25,72 18,75 10,72")
    static let portraitSignature = BrushPath(svg: "M58,101 C60,97 62,105 65,100 C67,96 69,103 72,99")

    /// 캔버스 격자 좌표를 표지 좌표로 바꿉니다.
    static func onCanvas(_ at: CGPoint) -> CGPoint {
        CGPoint(x: canvasLeft, y: canvasTop) + at * (canvasWidth / canvasGrid)
    }

    /// 매번 다른 키를 고르되 같은 시간에는 늘 같은 키입니다. 마지막 칸은 스페이스 바입니다.
    static func key(for stroke: Int) -> Int { (stroke * 11 + stroke * stroke * 3 + 4) % keyCount }

    /// 키가 키보드 가운데에서 얼마나 왼쪽(-1), 오른쪽(1)에 있는지입니다.
    static func keySide(_ key: Int) -> Double {
        key == keyCount - 1 ? 0 : Double(key % keyColumns - 3) / 3
    }

    /// 마시는 진행 `sip`에서 꿀꺽 넘기는 정도(-1...1)입니다. 세 모금입니다.
    static func gulp(at sip: Double) -> Double {
        sip > 0.2 && sip < 0.88 ? sin((sip - 0.2) / 0.68 * .pi * 6) : 0
    }
}

private typealias Step = Move<CompletingCue>

/// 벽에 철썩 붙어 미끄러지다가 다시 웅크려 튀어 나갑니다.
private func cling(_ millis: Int, onLeft: Bool, from: Double, to: Double) -> Step {
    Move(millis) { progress in
        let impact = pow(max(1 - progress / 0.4, 0), 2)
        let windUp = progress > 0.65 ? sin(.pi * (progress - 0.65) / 0.35) * 0.8 : 0
        let squeeze = max(impact, windUp)
        let scaleX = 1 - 0.22 * squeeze
        let halfWidth = CompletingStage.mascotHalfWidth * scaleX
        let away: Double = onLeft ? 1 : -1
        let gap = CompletingStage.wallGap
        return MascotPose(
            x: onLeft ? gap + halfWidth : 1 - gap - halfWidth,
            y: from + (to - from) * progress * progress,
            scaleX: scaleX,
            scaleY: 1 + 0.12 * squeeze,
            rotation: -away * 6 * windUp,
            look: CGPoint(x: away * 0.9, y: -0.3),
            squint: 0.27 * impact
        )
    }
}

/// 졸린 눈으로 두 번 꾸벅입니다.
private func doze(_ millis: Int, _ at: CGPoint) -> Step {
    Move(millis) { progress in
        let phase = (progress * 2).truncatingRemainder(dividingBy: 1)
        let nod = phase < 0.8 ? smooth(phase / 0.8) : 1 - smooth((phase - 0.8) / 0.2)
        return MascotPose(
            x: at.x,
            y: at.y,
            scaleX: 1 + 0.03 * nod,
            scaleY: 1 - 0.05 * nod,
            rotation: 9 * nod,
            look: CGPoint(x: 0.2, y: 0.8),
            eyes: .sleepy
        )
    }
}

/// 캔을 얼굴 앞으로 들어 세 모금 마십니다.
private func drink(_ millis: Int, _ at: CGPoint) -> Step {
    Move(millis) { progress in
        let lean = smooth(progress / 0.2) * (1 - smooth((progress - 0.9) / 0.1))
        let gulp = CompletingProps.gulp(at: progress)
        return MascotPose(
            x: at.x,
            y: at.y,
            scaleX: 1 - 0.025 * gulp,
            scaleY: 1 + 0.035 * gulp,
            rotation: -7 * lean,
            look: CGPoint(x: 0.3, y: -0.6),
            eyes: .smile
        )
    }
}

/// 에너지가 차오릅니다. 쭉 늘어나며 부르르 떨고 눈이 별처럼 반짝입니다.
private func powerUp(_ millis: Int, _ at: CGPoint) -> Step {
    Move(millis) { progress in
        let rise = smooth(progress / 0.25) * (1 - smooth((progress - 0.75) / 0.25))
        let shake = sin(2 * .pi * progress * Double(millis) / 38) * 0.006 * rise
        return MascotPose(
            x: at.x + shake,
            y: at.y,
            scaleX: 1 - 0.08 * rise,
            scaleY: 1 + 0.12 * rise,
            look: CGPoint(x: 0, y: -0.2),
            eyes: .sparkle
        )
    }
}

/// 어지러워 고개를 좌우로 휘청이다가 차츰 바로 섭니다.
private func wobble(_ millis: Int, _ at: CGPoint) -> Step {
    Move(millis) { progress in
        MascotPose(
            x: at.x,
            y: at.y,
            scaleY: 1 - 0.03 * sin(.pi * progress),
            rotation: 12 * sin(2 * .pi * progress * 2) * (1 - progress),
            eyes: .dizzy
        )
    }
}

/// 누를 키 쪽으로 몸을 숙이며 내리찍습니다. 키를 누르는 순간(한 타의 가운데)에 가장 깊습니다.
private func typingPose(_ millis: Double) -> MascotPose {
    let keystroke = Double(CompletingProps.keystrokeMillis)
    let stroke = Int(millis / keystroke)
    let dip = sin(.pi * millis.truncatingRemainder(dividingBy: keystroke) / keystroke)
    let side = CompletingProps.keySide(CompletingProps.key(for: stroke))
    let home = CompletingStage.home
    return MascotPose(
        x: home.x + side * 0.02 * dip,
        y: home.y + 0.01 * dip,
        scaleX: 1 + 0.05 * dip,
        scaleY: 1 - 0.07 * dip,
        rotation: side * 8 * dip,
        look: CGPoint(x: side * 0.7, y: 0.9),
        eyes: .focus
    )
}

/// 바로 선 마스코트의 붓털 끝이 캔버스 격자 `at`에 닿는 발끝 자리입니다.
private func brushAt(_ at: CGPoint) -> CGPoint {
    CompletingProps.onCanvas(at) - MascotDrawing.brushTipOffset(size: CompletingStage.mascotSize)
}

private func tip(_ path: BrushPath, end: Bool = false) -> CGPoint { brushAt(path.at(end ? 1 : 0)) }

private func paint(_ millis: Int, _ stroke: BrushPath) -> Step {
    paintAlong(millis, stroke: stroke, toStage: CompletingProps.onCanvas, size: CompletingStage.mascotSize)
}

private func hop(_ millis: Int, from: CGPoint, to: CGPoint) -> Step { leap(millis, from: from, to: to, lift: 0.035) }

private func interlude(_ moves: Step...) -> Act<CompletingAct, CompletingCue> { Act(kind: .interlude, moves: moves) }

enum StoryCompleting {
    private static let home = CompletingStage.home
    private static let floor = CompletingStage.floor
    private static let lookUp = CGPoint(x: 0, y: -1)
    private static let firstChip = CompletingProps.chips[CompletingProps.picked[0].index].standing
    private static let secondChip = CompletingProps.chips[CompletingProps.picked[1].index].standing
    private static let thirdChip = CompletingProps.chips[CompletingProps.picked[2].index].standing
    private static let underFirst = CGPoint(x: 0.19, y: floor)
    private static let underThird = CGPoint(x: 0.81, y: floor)
    private static let hopLeft = CGPoint(x: 0.2, y: floor)
    private static let hopRight = CGPoint(x: 0.8, y: floor)
    private static let strolled = CGPoint(x: 0.74, y: floor)
    private static let strolledLeft = CGPoint(x: 0.26, y: floor)
    private static let wallLeft = CompletingStage.wallGap + CompletingStage.mascotHalfWidth
    private static let wallRight = 1 - CompletingStage.wallGap - CompletingStage.mascotHalfWidth
    /// 점프 꼭대기에서 머리가 카드 아래 변에 닿는 높이입니다.
    private static let headbuttLift = floor - CompletingProps.storylineBottom - CompletingStage.mascotHeight

    private static var keywordsAct: Act<CompletingAct, CompletingCue> {
        Act(
            kind: .keywords,
            moves: [
                stand(360, home, look: lookUp),
                crouch(140, home),
                leap(380, from: home, to: firstChip, lift: 0.1),
                crouch(150, firstChip).cue(.keyword1).eyes(.smile),
                leap(340, from: firstChip, to: secondChip, lift: 0.1),
                crouch(150, secondChip).cue(.keyword2).eyes(.smile),
                leap(340, from: secondChip, to: thirdChip, lift: 0.1),
                crouch(170, thirdChip, depth: 1.2).cue(.keyword3).eyes(.smile),
                stand(320, thirdChip, look: CGPoint(x: -0.6, y: 0.8)).eyes(.wink),
                leap(480, from: thirdChip, to: home, lift: 0.06).cue(.keywordsLeave),
                crouch(160, home),
                stand(240, home),
            ]
        )
    }

    private static var storylineAct: Act<CompletingAct, CompletingCue> {
        Act(
            kind: .storyline,
            moves: [
                stand(460, home, look: lookUp),
                leap(320, from: home, to: underFirst, lift: 0.08),
                stand(440, underFirst, look: lookUp).cue(.storyline1Look),
                leap(440, from: underFirst, to: underThird, lift: 0.14),
                stand(400, underThird, look: lookUp).cue(.storyline3Look),
                leap(320, from: underThird, to: home, lift: 0.06),
                crouch(180, home, look: lookUp),
                leap(560, from: home, to: home, lift: headbuttLift).cue(.storylinePick),
                crouch(160, home).eyes(.sparkle),
                stand(560, home, look: lookUp).eyes(.sparkle),
            ]
        )
    }

    private static var energyAct: Act<CompletingAct, CompletingCue> {
        Act(
            kind: .energy,
            moves: [
                doze(1000, home).cue(.doze),
                stand(280, home, look: lookUp).cue(.canDrop),
                crouch(110, home, look: CGPoint(x: 0.4, y: -0.8)),
                leap(380, from: home, to: home, lift: 0.1).cue(.canCatch),
                crouch(120, home),
                drink(1250, home).cue(.drink),
                powerUp(800, home).cue(.powerUp),
            ]
        )
    }

    private static var typingAct: Act<CompletingAct, CompletingCue> {
        let typing = CompletingProps.keystrokeMillis * CompletingProps.keystrokes
        return Act(
            kind: .typing,
            moves: [
                stand(300, home, look: CGPoint(x: 0, y: 0.8)).eyes(.sparkle),
                Move(typing, cue: .typing) { progress in typingPose(progress * Double(typing)) },
                crouch(140, home).cue(.typingDone),
                leap(360, from: home, to: home, lift: 0.16).eyes(.smile),
                crouch(120, home).eyes(.smile),
            ]
        )
    }

    private static var paintingAct: Act<CompletingAct, CompletingCue> {
        let props = CompletingProps.self
        let moon = brushAt(props.portraitMoon)
        let blush = brushAt(props.portraitBlush)
        return Act(
            kind: .painting,
            moves: [
                stand(320, home, look: lookUp).cue(.hat),
                crouch(140, home, depth: 1.1).eyes(.smile),
                stand(160, home, look: CGPoint(x: 0.8, y: 0.8)),
                crouch(110, home, look: CGPoint(x: 0.8, y: 0.8)),
                leap(360, from: home, to: home, lift: 0.08).cue(.brush),
                crouch(110, home),
                leap(420, from: home, to: moon, lift: 0.1),
                crouch(240, moon, depth: 1.2).cue(.moon),
                hop(150, from: moon, to: tip(props.portraitHair)),
                paint(800, props.portraitHair).cue(.hair),
                hop(170, from: tip(props.portraitHair, end: true), to: tip(props.portraitFace)),
                paint(560, props.portraitFace).cue(.face),
                hop(140, from: tip(props.portraitFace, end: true), to: blush),
                crouch(180, blush, depth: 0.9).cue(.blush),
                hop(150, from: blush, to: tip(props.portraitScarf)),
                paint(420, props.portraitScarf).cue(.scarf),
                hop(160, from: tip(props.portraitScarf, end: true), to: tip(props.portraitSignature)),
                paint(360, props.portraitSignature).cue(.signature),
                leap(420, from: tip(props.portraitSignature, end: true), to: home, lift: 0.08),
                crouch(140, home),
                stand(260, home, look: CGPoint(x: -0.4, y: -0.7)).eyes(.wink),
                crouch(150, home, depth: 1.2),
                leap(560, from: home, to: home, lift: 0.22).cue(.toss).eyes(.smile),
                crouch(160, home, depth: 1.1).eyes(.smile),
                stand(420, home, look: lookUp).eyes(.smile),
            ]
        )
    }

    private static var bouncingAct: Act<CompletingAct, CompletingCue> {
        Act(
            kind: .bouncing,
            moves: [
                crouch(140, home),
                leap(420, from: home, to: hopLeft, lift: 0.28).eyes(.smile),
                crouch(130, hopLeft),
                leap(680, from: hopLeft, to: hopRight, lift: 0.85, spins: 1).eyes(.smile),
                crouch(170, hopRight, depth: 1.2).eyes(.dizzy),
                wobble(360, hopRight),
                leap(360, from: hopRight, to: home, lift: 0.2),
                crouch(120, home),
                leap(240, from: home, to: home, lift: 0.1).eyes(.smile),
                crouch(100, home),
                stand(260, home),
            ]
        )
    }

    private static var wallJumpAct: Act<CompletingAct, CompletingCue> {
        Act(
            kind: .wallJump,
            moves: [
                crouch(150, home, depth: 1.2),
                leap(380, from: home, to: CGPoint(x: wallLeft, y: 0.80), lift: 0.18),
                cling(520, onLeft: true, from: 0.80, to: 0.90),
                leap(440, from: CGPoint(x: wallLeft, y: 0.90), to: CGPoint(x: wallRight, y: 0.60), lift: 0.16),
                cling(480, onLeft: false, from: 0.60, to: 0.70),
                leap(440, from: CGPoint(x: wallRight, y: 0.70), to: home, lift: 0.14, spins: -1),
                crouch(180, home, depth: 1.3).eyes(.dizzy),
                wobble(420, home),
                stand(280, home),
            ]
        )
    }

    /// 바쁜 막 사이마다 쉼을 두어 한 장면씩 끝나는 느낌을 줍니다.
    static let choreography = Choreography<CompletingAct, CompletingCue>([
        keywordsAct,
        interlude(idle(1100, home)),
        storylineAct,
        interlude(
            stroll(1500, from: home, to: strolled, hops: 4).eyes(.smile),
            idle(1000, strolled, glances: [CGPoint(x: -0.8, y: -0.3)]),
            stroll(1150, from: strolled, to: home, hops: 3).eyes(.smile)
        ),
        energyAct,
        typingAct,
        interlude(stretch(900, home), idle(600, home, glances: [])),
        paintingAct,
        interlude(
            stroll(1150, from: home, to: strolledLeft, hops: 3).eyes(.smile),
            idle(900, strolledLeft, glances: [CGPoint(x: 0.8, y: -0.6)]),
            stroll(1150, from: strolledLeft, to: home, hops: 3).eyes(.smile)
        ),
        bouncingAct,
        wallJumpAct,
        interlude(
            idle(1400, home, glances: [CGPoint(x: 0.8, y: 0), CGPoint(x: -0.8, y: 0), CGPoint(x: 0, y: 0.8)])
        ),
    ])

    static func moment(at millis: Int) -> MascotMoment<CompletingAct> { choreography.moment(at: millis) }
    static func cueStart(_ cue: CompletingCue) -> Int { choreography.cueStart(cue) }
    static func cueMillis(_ cue: CompletingCue) -> Int { choreography.cueMillis(cue) }
    static func cueProgress(_ cue: CompletingCue, _ actMillis: Int) -> Double {
        choreography.cueProgress(cue, actMillis: actMillis)
    }

    /// 몇 번째 키를 누르는지와 그 안에서 얼마나 진행했는지(0...1)입니다.
    static func keystroke(at actMillis: Int) -> (stroke: Int, progress: Double) {
        let keystroke = CompletingProps.keystrokeMillis
        let typing = min(max(actMillis - cueStart(.typing), 0), keystroke * CompletingProps.keystrokes - 1)
        return (typing / keystroke, Double(typing % keystroke) / Double(keystroke))
    }

    /// 소품이 막 시작에 살짝 넘치며 나타나고 막 끝에 사라지는 정도입니다. `enterDelay`만큼 늦게 나타납니다.
    static func propVisibility(_ act: CompletingAct, _ actMillis: Int, enterDelay: Int = 0) -> Double {
        let enter = easeOutBack(clamp(Double(actMillis - enterDelay) / 320))
        let exit = clamp(Double(actMillis - (choreography.actMillis(act) - 320)) / 320)
        return enter * (1 - exit)
    }
}
