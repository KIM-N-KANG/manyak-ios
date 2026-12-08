import Foundation
import ManyakDesignSystem

// 채팅 실시간 이미지를 기다리는 동안 마스코트가 연기하는 안무입니다. 처음 한 번 화가 베레모를 쓰고 붓을 집어 든
// 뒤, 4:3 가로 도화지에 밤 창가에서 달을 보는 인물 한 장을 밑그림, 밑칠, 인물, 마무리 순서로 천천히 그립니다.
// 밑그림을 마치면 휴 하고 숨을 고르고, 인물을 마치면 그림을 올려다보며 딴짓하다 번뜩이며, 물감 색을 바꿀 때마다
// 물그릇에 붓을 헹굽니다. 무대 시작부터 15초에 사인을 마치고, 완성 그림을 감상한 뒤 종이를 넘겨 다시 그립니다.
//
// 좌표는 무대 폭을 1로 둔 값입니다(4:3이라 높이는 3/4). 도화지 안의 그림은 도화지 폭을 84칸으로 둔 격자 좌표로
// 적고, 붓길은 SVG path 문자열로 적어 그리는 쪽과 마스코트가 같은 길을 씁니다. 웹, Android와 같은 값입니다.

enum ChatRealtimeImageAct: Int, CaseIterable, Sendable {
    case gearUp
    case sketch
    case relief
    case wash
    case figure
    case daydream
    case finish
    case showcase
    case pageTurn
}

/// 소품과 그림이 마스코트의 동작에 맞춰 바뀌는 순간입니다. 그림 cue는 그 획을 긋는 동작에 붙습니다.
enum ChatRealtimeImageCue: CaseIterable, Sendable {
    case hat
    case brush
    case window
    case mullionV
    case mullionH
    case outline
    case exhale
    case rinse1
    case night
    case hair
    case face
    case eye
    case ponder
    case idea
    case rinse2
    case beam
    case cheek
    case sign
    case showcase
    case turn
    case rinse3
}

/// 붓털에 묻은 물감입니다.
enum ChatRealtimeImagePaint: Sendable {
    case pencil
    case gray
    case green
}

enum ChatRealtimeImageChoreography {
    static let stageHeight = 3.0 / 4.0
    static let mascotSize = 0.15
    static let floor = stageHeight - 0.07
    static let mascotHalfWidth = mascotSize * MascotDrawing.widthRatio / 2
    static let mascotHeight = mascotSize * MascotDrawing.heightRatio

    static let home = StagePoint(x: 0.2, y: floor)
    /// 붓을 집기 전 바닥에 누운 붓의 쥔 자리입니다. 붓털이 오른쪽을 향합니다.
    static let brushOnFloor = StagePoint(x: 0.33, y: floor - 0.005)
    /// 붓을 낚아채는 순간입니다. 점프의 이 비율에서 붓이 손에 들어옵니다.
    static let brushCatch = 0.65

    // 이젤에 세운 4:3 가로 도화지입니다. 격자는 폭 84칸, 높이 63칸입니다.
    static let paperGrid = 84.0
    static let gridHeight = 63.0
    static let paperWidth = 0.54
    static let paperLeft = 0.38
    static let paperTop = 0.1
    static let paperRight = paperLeft + paperWidth
    static let paperBottom = paperTop + paperWidth * gridHeight / paperGrid

    /// 붓털 끝이 발끝 가운데에서 얼마나 떨어져 있는지입니다.
    static func brushTipOffset(
        rotation: Double = 0,
        scaleX: Double = 1,
        scaleY: Double = 1,
        brush: Double = 0
    ) -> StagePoint {
        StagePoint(
            MascotDrawing.brushTipOffset(
                size: mascotSize,
                rotation: rotation,
                scaleX: scaleX,
                scaleY: scaleY,
                brush: brush
            )
        )
    }

    /// 도화지 격자 좌표를 무대 좌표로 바꿉니다.
    static func onPaper(_ at: StagePoint) -> StagePoint {
        StagePoint(x: paperLeft, y: paperTop) + at * (paperWidth / paperGrid)
    }

    /// 바로 선 마스코트의 붓털 끝이 도화지 격자 `at`에 닿는 발끝 자리입니다.
    private static func brushAt(_ at: StagePoint) -> StagePoint {
        onPaper(at) - brushTipOffset()
    }

    /// 밑그림. 창턱을 긋고 오른쪽 창틀을 올라 아치를 넘어 왼쪽 창틀로 내려옵니다.
    static let window = StageBrushPath(svg: "M4,54 L47,54 L47,26 C47,15 38,9 28,9 C18,9 9,15 9,26 L9,54")
    /// 창살 십자입니다.
    static let mullionV = StageBrushPath(svg: "M28,10 L28,53")
    static let mullionH = StageBrushPath(svg: "M10,32 L46,32")
    /// 창 쪽 어깨에서 턱 밑을 지나 얼굴 앞선을 타고 정수리, 뒤통수, 목덜미를 거쳐 등 쪽 어깨로 흐르는 인물 윤곽입니다.
    /// 동그란 머리와 대칭 어깨로 그리면 사람 아이콘처럼 보여 옆모습의 비대칭 선으로 잡습니다.
    static let outline = StageBrushPath(
        svg: "M53,63 C54,53 59,46 63,44 C61,40 58,36 58,30 C58,21 63,16 68,16 C74,16 76,22 75,28 C74,34 70,38 71,41 "
            + "C77,44 80,52 81,63"
    )
    /// 칠하지 않고 남겨 둔 달과, 그 위를 밤 색으로 덮어 초승달로 만드는 원입니다.
    static let moonAt = StagePoint(x: 20, y: 21)
    static let moonRadius = 4.2
    static let moonShadowAt = StagePoint(x: 22.2, y: 19.6)
    static let moonShadowRadius = 3.6
    /// 창 안을 위에서 아래로 넓은 붓으로 세 번 쓸어 내리는 지그재그입니다.
    static let night = StageBrushPath(svg: "M15,17 L41,14 L11,30 L45,28 L11,46 L45,45")
    /// 이마에서 정수리를 넘어 등 뒤로 흘러내리는 머리카락입니다.
    static let hair = StageBrushPath(svg: "M59,20 C61,14 71,13 74,19 C77,25 74,33 77,40 C79,46 77,50 80,54")
    /// 창 쪽을 보는 옆얼굴의 이마, 코, 입술, 턱입니다.
    static let face = StageBrushPath(
        svg: "M59.5,21 Q57,24.5 58,27.5 L55.5,29.5 Q57.5,30.5 57.5,31.5 Q57,33 58.5,33.5 Q59.5,37 63.5,38.5"
    )
    /// 감은 눈입니다.
    static let eye = StageBrushPath(svg: "M59.2,25.8 Q60.8,27 62.4,26")
    /// 마무리. 창 위쪽에서 인물 쪽으로 쏟아지는 달빛의 가운데 줄과 위, 아래 가장자리입니다.
    static let beam = StageBrushPath(svg: "M40,13 L69,63")
    static let beamTop = (left: StagePoint(x: 36, y: 13), right: StagePoint(x: 44, y: 13))
    static let beamBottom = (left: StagePoint(x: 56, y: 63), right: StagePoint(x: 82, y: 63))
    static let cheekAt = StagePoint(x: 61, y: 31)
    /// 오른쪽 아래 사인입니다.
    static let sign = StageBrushPath(svg: "M71,59.5 Q72.5,56.5 74,59 Q75.5,61 77,58.5 L79,59.8")

    // 헹굴 때 붓을 기울이는 각도와 몸이 찌그러지는 정도입니다. 붓털 끝이 발치 물그릇에 잠깁니다.
    private static let rinseBrush = 60.0
    private static let rinseScaleX = 1.08
    private static let rinseScaleY = 0.9

    // 집 자리 발치의 물그릇입니다. 헹굴 때 붓털 끝이 닿는 자리를 가운데로 두고, 테 아래가 물입니다.
    static let bowlX =
        home.x + brushTipOffset(scaleX: rinseScaleX, scaleY: rinseScaleY, brush: rinseBrush).x
    static let bowlHalfWidth = 0.024
    static let bowlRim = floor - 0.017
}

// MARK: - 막

extension ChatRealtimeImageChoreography {
    // 연필처럼 가는 선, 넓게 눌러 칠하는 밑칠, 굵은 붓결입니다. 천천히 그어 끌림도 얕게 둡니다.
    private static let pencilLean = 14.0
    private static let washLean = 20.0
    private static let brushyLean = 18.0

    private static let cheek = brushAt(cheekAt)
    private static let lookAtPaper = StagePoint(x: 0.8, y: -0.2)

    /// 붓길의 시작점이나 끝점에 붓털 끝이 닿는 발끝 자리입니다.
    private static func tip(_ stroke: StageBrushPath, end: Bool = false) -> StagePoint {
        brushAt(stroke.at(end ? 1 : 0))
    }

    /// 처음 한 번만 연기하는 준비 막입니다. 떨어지는 베레모를 머리로 받고, 발치의 붓을 뛰어올라 낚아챕니다.
    private static let introActs = [
        StageAct(
            kind: .gearUp,
            moves: [
                .stand(380, at: home, look: StagePoint(x: 0, y: -1)).cue(.hat),
                .crouch(150, at: home, depth: 1.1).eyes(.smile),
                .stand(180, at: home, look: StagePoint(x: 0.8, y: 0.8)),
                .crouch(110, at: home, look: StagePoint(x: 0.8, y: 0.8)),
                .leap(360, from: home, to: home, lift: 0.07).cue(.brush),
                .crouch(120, at: home),
            ]
        )
    ]

    private static let loopActs = [
        StageAct(
            kind: .sketch,
            moves: [
                .stand(100, at: home, look: lookAtPaper),
                .crouch(140, at: home),
                .leap(420, from: home, to: tip(window), lift: 0.045),
                trace(1100, window, lean: pencilLean).cue(.window),
                hop(260, from: tip(window, end: true), to: tip(mullionV)),
                trace(340, mullionV, lean: pencilLean).cue(.mullionV),
                hop(240, from: tip(mullionV, end: true), to: tip(mullionH)),
                trace(300, mullionH, lean: pencilLean).cue(.mullionH),
                hop(280, from: tip(mullionH, end: true), to: tip(outline)),
                trace(720, outline, lean: pencilLean).cue(.outline),
                .leap(420, from: tip(outline, end: true), to: home, lift: 0.04).turningBrush(flick(24)),
            ]
        ),
        StageAct(
            kind: .relief,
            moves: [
                .crouch(150, at: home, depth: 1.1),
                exhale(560).cue(.exhale),
                perk(200),
                rinse(460).cue(.rinse1),
            ]
        ),
        StageAct(
            kind: .wash,
            moves: [
                .crouch(120, at: home),
                .leap(440, from: home, to: tip(night), lift: 0.06),
                trace(1140, night, lean: washLean, press: 1).cue(.night),
            ]
        ),
        StageAct(
            kind: .figure,
            moves: [
                hop(320, from: tip(night, end: true), to: tip(hair)),
                trace(480, hair, lean: brushyLean, press: 0.7).cue(.hair),
                hop(260, from: tip(hair, end: true), to: tip(face)),
                trace(330, face, lean: 8).cue(.face),
                hop(220, from: tip(face, end: true), to: tip(eye)),
                trace(220, eye, lean: 6).cue(.eye),
                .leap(440, from: tip(eye, end: true), to: home, lift: 0.05).turningBrush(flick(24)),
                .crouch(130, at: home),
            ]
        ),
        StageAct(
            kind: .daydream,
            moves: [
                ponder(640).cue(.ponder),
                .stand(90, at: home, look: lookAtPaper),
                // 번뜩여 뛰어오르며 붓을 손끝에서 한 바퀴 돌립니다.
                .leap(320, from: home, to: home, lift: 0.06).turningBrush { fraction in
                    -360 * StageCurve.smooth(fraction)
                }
                .cue(.idea),
                .crouch(130, at: home),
                rinse(460).cue(.rinse2),
            ]
        ),
        StageAct(
            kind: .finish,
            moves: [
                .crouch(110, at: home, depth: 1.1),
                .leap(440, from: home, to: tip(beam), lift: 0.05),
                trace(560, beam, lean: washLean, press: 1).cue(.beam),
                hop(280, from: tip(beam, end: true), to: cheek),
                dab(220, at: cheek).cue(.cheek),
                hop(280, from: cheek, to: tip(sign)),
                trace(380, sign, lean: 12).cue(.sign),
            ]
        ),
        StageAct(
            kind: .showcase,
            moves: [
                .leap(460, from: tip(sign, end: true), to: home, lift: 0.06).turningBrush(flick(30)),
                .crouch(150, at: home, depth: 1.1),
                admire(900).cue(.showcase),
            ]
        ),
        StageAct(
            kind: .pageTurn,
            moves: [
                .idle(760, at: home, glances: [StagePoint(x: 0.7, y: -0.9)]).cue(.turn),
                rinse(460).cue(.rinse3),
            ]
        ),
    ]

    private static let intro = StageChoreography(introActs)
    private static let loop = StageChoreography(loopActs)
    private static let cueAct: [ChatRealtimeImageCue: ChatRealtimeImageAct] = Dictionary(
        loopActs.flatMap { act in act.moves.compactMap { move in move.cue.map { ($0, act.kind) } } },
        uniquingKeysWith: { first, _ in first }
    )

    /// 준비 막의 길이입니다. 이 시간이 지나면 밑그림부터 한 바퀴를 반복합니다.
    static let introMillis = intro.loopMillis
    static let loopMillis = loop.loopMillis

    /// 무대가 시작된 뒤의 시각에 마스코트가 어느 막에서 어떤 자세인지입니다. 준비 막은 처음 한 번만 연기합니다.
    static func moment(at millis: Int) -> StageMoment {
        millis < introMillis ? intro.moment(at: millis) : loop.moment(at: millis - introMillis)
    }

    private static func owner(_ cue: ChatRealtimeImageCue) -> StageChoreography {
        intro.has(cue) ? intro : loop
    }

    /// `cue` 동작이 막 안에서 시작하는 시각입니다.
    static func cueStart(_ cue: ChatRealtimeImageCue) -> Int { owner(cue).cueStart(cue) }

    /// `cue` 동작의 길이입니다.
    static func cueMillis(_ cue: ChatRealtimeImageCue) -> Int { owner(cue).cueMillis(cue) }

    /// `cue` 동작이 막 안의 시각에 얼마나 진행했는지(0...1)입니다.
    static func cueProgress(_ cue: ChatRealtimeImageCue, actMillis: Int) -> Double {
        owner(cue).cueProgress(cue, actMillis: actMillis)
    }

    /// 반복하는 막이 한 바퀴 안에서 시작하는 시각입니다.
    static func actStart(_ kind: ChatRealtimeImageAct) -> Int { loop.actStart(kind) }

    /// 그림 `cue`의 획을 긋는 동작이 시작된 뒤 흐른 시간입니다. 지난 막의 획은 다 그린 것(+∞)으로 보고, 아직 오지
    /// 않은 막과 준비 막에서는 시작 전(-∞)으로 봅니다. 한 장의 그림이 여러 막에 걸쳐 쌓이게 합니다.
    static func painted(_ cue: ChatRealtimeImageCue, act: ChatRealtimeImageAct, actMillis: Int) -> Double {
        guard let at = cueAct[cue], act != .gearUp, at.rawValue <= act.rawValue else { return -.infinity }
        guard at == act else { return .infinity }
        return Double(actMillis - loop.cueStart(cue))
    }

    /// 붓털에 묻은 물감입니다. 밑그림은 연필 회색, 휴에서 헹군 뒤 밑칠과 인물은 회색, 딴짓에서 헹군 뒤 마무리는 옅은
    /// 초록이고, 종이를 넘기며 헹구면 연필 회색으로 돌아옵니다. 헹구는 동작의 한가운데를 지나면 바뀝니다.
    static func paint(_ act: ChatRealtimeImageAct, actMillis: Int) -> ChatRealtimeImagePaint {
        func rinsed(_ cue: ChatRealtimeImageCue) -> Bool {
            actMillis >= loop.cueStart(cue) + loop.cueMillis(cue) / 2
        }
        switch act {
        case .gearUp, .sketch: return .pencil
        case .relief: return rinsed(.rinse1) ? .gray : .pencil
        case .wash, .figure: return .gray
        case .daydream: return rinsed(.rinse2) ? .green : .gray
        case .finish, .showcase: return .green
        case .pageTurn: return rinsed(.rinse3) ? .pencil : .green
        }
    }

    /// 무대 시작부터 사인을 마치는 시각입니다.
    static let finishMillis = introMillis + actStart(.finish) + cueStart(.sign) + cueMillis(.sign)

    /// 동작 줄이기에서 멈춰 보일 장면입니다. 완성한 그림을 반짝이는 눈으로 올려다보는 순간입니다.
    static let stillMillis = introMillis + actStart(.showcase) + cueStart(.showcase) + cueMillis(.showcase) / 2
}

// MARK: - 이 장면만의 낱동작

extension ChatRealtimeImageChoreography {
    /// 도화지 붓길을 붓털 끝으로 따라 긋습니다. 붓털 끝을 붓길에 붙잡은 채 나아가는 쪽으로 몸을 기울이되 양 끝에서는
    /// 바로 서고, 눈은 붓끝을 봅니다. `lean`만큼 붓털 끝이 진행 반대쪽으로 끌리게 붓을 눕히고, `press`만큼 붓털을
    /// 누릅니다. 둘 다 양 끝에서 0으로 모읍니다.
    private static func trace(_ millis: Int, _ stroke: StageBrushPath, lean: Double, press: Double = 0) -> StageMove {
        StageMove(millis) { fraction in
            let direction = stroke.heading(fraction)
            let envelope = min(1, fraction / 0.08, (1 - fraction) / 0.08)
            let rotation = 12 * direction.x * envelope
            let brush = lean * direction.x * envelope
            let target = onPaper(stroke.at(fraction))
            let offset = brushTipOffset(rotation: rotation, brush: brush)
            return MascotPose(
                x: target.x - offset.x,
                y: target.y - offset.y,
                rotation: rotation,
                look: CGPoint(x: 0.7, y: 0.6),
                brush: brush,
                press: press * envelope
            )
        }
    }

    /// 획을 마치고 붓을 뗄 때 털 끝이 위로 톡 튀었다가 스프링처럼 제자리로 돌아오는 붓 회전입니다.
    private static func flick(_ amount: Double) -> @Sendable (Double) -> Double {
        { fraction in -amount * exp(-5 * fraction) * sin(3 * .pi * fraction) }
    }

    /// 붓길 사이를 짧게 건너뛰며 뗀 붓을 톡 튕깁니다.
    private static func hop(_ millis: Int, from: StagePoint, to: StagePoint) -> StageMove {
        .leap(millis, from: from, to: to, lift: 0.02).turningBrush(flick(16))
    }

    /// 숨을 내쉬듯 천천히 납작해지며 웃는 눈으로 감습니다. 그동안 붓은 어깨에 기대듯 위로 세웠다가 내립니다.
    private static func exhale(_ millis: Int) -> StageMove {
        StageMove(millis) { fraction in
            let sink = StageCurve.smooth(fraction / 0.7)
            return MascotPose(
                x: home.x,
                y: home.y,
                scaleX: 1 + 0.1 * sink,
                scaleY: 1 - 0.13 * sink,
                rotation: -3 * sin(.pi * fraction),
                look: CGPoint(x: -0.4, y: 0.2),
                eyes: .smile,
                brush: -140 * StageCurve.smooth(fraction / 0.3) * (1 - StageCurve.smooth((fraction - 0.7) / 0.3))
            )
        }
    }

    /// 납작해진 몸이 통 하고 원래대로 돌아옵니다. `exhale`이 끝난 모양에서 시작합니다.
    private static func perk(_ millis: Int) -> StageMove {
        StageMove(millis) { fraction in
            let back = StageCurve.easeOutBack(fraction)
            return MascotPose(
                x: home.x,
                y: home.y,
                scaleX: 1.1 - 0.1 * back,
                scaleY: 0.87 + 0.13 * back,
                eyes: fraction < 0.5 ? .smile : .round
            )
        }
    }

    /// 도화지를 올려다보며 고개를 왼쪽, 오른쪽으로 갸웃거립니다. 물그릇 쪽(오른쪽)으로는 얕게 기울여 붓털이 닿지 않게
    /// 합니다.
    private static func ponder(_ millis: Int) -> StageMove {
        StageMove(millis) { fraction in
            let sway = sin(2 * .pi * fraction)
            return MascotPose(
                x: home.x,
                y: home.y,
                scaleY: 1 + 0.015 * sin(4 * .pi * fraction),
                rotation: sway > 0 ? -8 * sway : -3 * sway,
                look: CGPoint(x: 0.6 + 0.3 * sway, y: -0.9)
            )
        }
    }

    /// 집 자리에서 몸을 낮추며 붓털 끝을 발치 물그릇에 담그고 좌우로 두 번 흔든 뒤 듭니다.
    private static func rinse(_ millis: Int) -> StageMove {
        StageMove(millis) { fraction in
            let dip = sin(.pi * fraction)
            let swish = sin(4 * .pi * fraction) * dip
            return MascotPose(
                x: home.x,
                y: home.y,
                scaleX: 1 + (rinseScaleX - 1) * dip,
                scaleY: 1 - (1 - rinseScaleY) * dip,
                look: CGPoint(x: 0.9, y: 0.9),
                brush: rinseBrush * dip + 6 * swish
            )
        }
    }

    /// 붓털 끝으로 도화지를 콕 찍습니다. 몸을 낮추는 동안 붓털이 눌립니다.
    private static func dab(_ millis: Int, at: StagePoint) -> StageMove {
        let move = StageMove.crouch(millis, at: at, depth: 0.9, look: StagePoint(x: 0.7, y: 0.6))
        return StageMove(millis) { fraction in
            var pose = move.pose(fraction)
            pose.press = sin(.pi * fraction)
            return pose
        }
    }

    /// 완성한 그림을 반짝이는 눈으로 올려다보며 붓을 높이 들었다 내립니다.
    private static func admire(_ millis: Int) -> StageMove {
        StageMove(millis) { fraction in
            let lift = sin(.pi * fraction)
            return MascotPose(
                x: home.x,
                y: home.y,
                scaleX: 1 - 0.04 * lift,
                scaleY: 1 + 0.06 * lift,
                look: CGPoint(x: 0.7, y: -0.8),
                eyes: .sparkle,
                brush: -150 * StageCurve.smooth(fraction / 0.3) * (1 - StageCurve.smooth((fraction - 0.75) / 0.25))
            )
        }
    }
}
