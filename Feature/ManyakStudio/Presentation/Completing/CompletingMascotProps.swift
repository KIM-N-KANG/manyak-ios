import ManyakDesignSystem
import SwiftUI

// 마스코트가 쥐거나 쓰는 소품과 표정을 거드는 소품입니다. 모양은 심벌 viewport(64단위) 좌표이고 웹, Android와 같은
// 값입니다.

private let boltAngles = [-70.0, -32, 30, 68, 112, -112]

extension StagePainter {
    /// 베레모와 붓입니다. 막 처음에 베레모가 흔들리며 떨어져 얹히고, 바닥의 붓이 점프에 맞춰 한 바퀴 돌며 손에
    /// 들어옵니다. 그림을 마치고 뛰어오르는 순간에는 둘 다 졸업 모자처럼 하늘로 던져 화면 위로 사라집니다.
    func drawPainterGear(_ actMillis: Int, pose: MascotPose, millis: Int) {
        let sinceToss = actMillis - StoryCompleting.cueStart(.toss)
        let facing = actMillis - StoryCompleting.cueStart(.face)
        let paint = (0..<StoryCompleting.cueMillis(.face)).contains(facing) ? palette.pencil : palette.brand
        if sinceToss >= 0 {
            // 던지는 순간의 자리에서 출발해 마스코트보다 빠르게 솟구치며 돕니다.
            let tossed = Double(sinceToss) / 1000
            let from = StoryCompleting.moment(at: millis - sinceToss).pose
            let hat = onBody(from, hatAnchor)
            let grip = onBody(from, brushGrip)
            let hatAt = CGPoint(x: hat.x - 0.25 * tossed, y: hat.y - 2.2 * tossed + tossed * tossed)
            inViewport(hatAt, angle: hatTilt - 540 * tossed) { $0.beret() }
            let brushAt = CGPoint(x: grip.x + 0.3 * tossed, y: grip.y - 2.6 * tossed + 1.2 * tossed * tossed)
            inViewport(brushAt, angle: brushTilt - 720 * tossed) { $0.brush(paint) }
            return
        }

        let fall = StoryCompleting.cueProgress(.hat, actMillis)
        let hat = onBody(pose, hatAnchor)
        inViewport(
            CGPoint(x: hat.x, y: hat.y - 1.2 * (1 - fall * fall)),
            angle: hatTilt + pose.rotation + 22 * sin(fall * .pi * 2.5) * (1 - fall),
            scaleX: pose.scaleX
        ) { $0.beret() }

        let held = onBody(pose, brushGrip)
        let heldAngle = brushTilt + pose.rotation
        let catchMillis = Double(StoryCompleting.cueMillis(.brush)) * CompletingProps.brushCatch
        let flight = clamp(Double(actMillis - StoryCompleting.cueStart(.brush)) / catchMillis)
        if flight >= 1 {
            inViewport(held, angle: heldAngle) { $0.brush(paint) }
            return
        }
        let floorBrush = CompletingProps.brushOnFloor
        let grip = floorBrush + (held - floorBrush) * flight - CGPoint(x: 0, y: 0.12 * sin(.pi * flight))
        inViewport(grip, angle: -450 + (heldAngle + 450) * flight) {
            $0.brush(mix(palette.paper, palette.pencil, 0.25))
        }
    }

    /// 에너지 드링크 캔입니다. 위에서 돌며 떨어져 점프한 손에 들어오고, 얼굴 앞으로 들어 기울여 세 모금 마신 뒤, 힘이
    /// 차오르는 순간 빙글 돌며 화면 밖으로 날아갑니다. 힘이 차오르는 동안 몸 둘레로 번개가 차례로 튑니다.
    func drawEnergyDrink(_ actMillis: Int, pose: MascotPose) {
        let props = CompletingProps.self
        let dropStart = StoryCompleting.cueStart(.canDrop)
        let catchAt =
            Double(StoryCompleting.cueStart(.canCatch)) + Double(StoryCompleting.cueMillis(.canCatch)) * props.canCatch
        let powerStart = StoryCompleting.cueStart(.powerUp)
        guard actMillis >= dropStart else { return }
        let at: CGPoint
        let angle: Double
        if Double(actMillis) < catchAt {
            let fall = Double(actMillis - dropStart) / (catchAt - Double(dropStart))
            let held = onBody(pose, props.canGrip)
            let from = props.canDropFrom
            at = CGPoint(x: from.x + (held.x - from.x) * fall, y: from.y + (held.y - from.y) * fall * fall)
            angle = 200 * (1 - fall) + pose.rotation * fall
        } else if actMillis < powerStart {
            let sip = StoryCompleting.cueProgress(.drink, actMillis)
            let raise = actMillis < StoryCompleting.cueStart(.drink) ? 0 : smooth(sip / 0.2)
            at = onBody(pose, props.canGrip + (props.canSip - props.canGrip) * raise)
            angle = props.canSipTilt * raise + 8 * CompletingProps.gulp(at: sip) + pose.rotation
        } else {
            let flown = Double(actMillis - powerStart) / 1000
            let from = onBody(pose, props.canSip)
            bolts(StoryCompleting.cueProgress(.powerUp, actMillis), pose: pose, actMillis: actMillis)
            at = CGPoint(x: from.x + 0.9 * flown, y: from.y - 1.8 * flown + 0.8 * flown * flown)
            angle = props.canSipTilt + 900 * flown
        }
        guard at.x <= 1.2, at.y >= -0.2 else { return }
        inViewport(at, angle: angle) { $0.can() }
    }

    /// 표정을 거드는 소품입니다. 카드를 올려다볼 때 머리 위 물음표, 꾸벅 졸 때 피어오르는 Z, 어지러울 때 머리 위를 도는
    /// 별을 그립니다.
    func drawMoodProps(_ act: CompletingAct, _ actMillis: Int, pose: MascotPose, millis: Int) {
        let top = pose.y - CompletingStage.mascotHeight * pose.scaleY
        if act == .storyline {
            for cue in [CompletingCue.storyline1Look, .storyline3Look] {
                let shown = sin(.pi * StoryCompleting.cueProgress(cue, actMillis))
                if shown > 0 {
                    question(CGPoint(x: pose.x + 0.075, y: top - 0.06), size: 0.04 * easeOutBack(min(shown * 1.6, 1)))
                }
            }
        }
        if act == .energy { snores(actMillis - StoryCompleting.cueStart(.doze), x: pose.x, top: top) }
        if pose.eyes == .dizzy {
            for index in 0..<3 {
                let angle = Double(millis) / 160 + Double(index) * 2 * .pi / 3
                let at = CGPoint(x: pose.x + cos(angle) * 0.075, y: top - 0.03 + sin(angle) * 0.022)
                sparkle(at * unit, radius: 0.02 * unit, palette.brand)
            }
        }
    }

    /// 힘이 차오르는 동안 몸 둘레로 번개가 차례로 튀어나와 깜빡이다가 사라집니다.
    private func bolts(_ progress: Double, pose: MascotPose, actMillis: Int) {
        let center = CGPoint(x: pose.x, y: pose.y - CompletingStage.mascotHeight * pose.scaleY * 0.55)
        let bolt = polygon([0.1, -1, -0.4, 0.08, 0.02, 0.08, -0.15, 1, 0.45, -0.18, 0.05, -0.18])
        for (index, degrees) in boltAngles.enumerated() {
            let pop = easeOutBack(clamp((progress - Double(index) * 0.07) / 0.15))
            let fade = 1 - clamp((progress - 0.82) / 0.18)
            let flicker = (actMillis / 70 + index) % 3 == 0 ? 0.75 : 1
            let size = 0.055 * pop * fade * flicker
            guard size > 0 else { continue }
            let radians = degrees * .pi / 180
            let at = center + CGPoint(x: sin(radians), y: -cos(radians)) * 0.15
            let painter = transformed {
                $0.translateBy(x: at.x * unit, y: at.y * unit)
                $0.rotate(by: .degrees(degrees))
                $0.scaleBy(x: size * unit, y: size * unit)
            }
            painter.fill(bolt, palette.brand)
        }
    }

    /// 꾸벅 조는 동안 머리 옆에서 Z가 차례로 피어올라 커지며 흐려집니다.
    private func snores(_ dozing: Int, x: Double, top: Double) {
        guard dozing <= StoryCompleting.cueMillis(.doze) else { return }
        for index in 0..<3 {
            let life = Double(dozing - index * 300) / 650
            guard life > 0, life < 1 else { continue }
            let size = (0.018 + 0.016 * life) * unit
            let at = CGPoint(x: x + 0.08 + 0.05 * life, y: top - 0.02 - 0.12 * life) * unit
            var path = Path()
            path.move(to: CGPoint(x: at.x - size, y: at.y - size))
            path.addLine(to: CGPoint(x: at.x + size, y: at.y - size))
            path.addLine(to: CGPoint(x: at.x - size, y: at.y + size))
            path.addLine(to: CGPoint(x: at.x + size, y: at.y + size))
            stroke(path, faded(palette.pencil, sin(.pi * life)), width: 0.009 * unit, round: true)
        }
    }

    /// 둥근 고리와 짧은 기둥, 아래 점으로 이룬 물음표입니다. `size`는 표지 폭 단위입니다.
    private func question(_ at: CGPoint, size: Double) {
        guard size > 0 else { return }
        let painter = transformed {
            $0.translateBy(x: at.x * unit, y: at.y * unit)
            $0.scaleBy(x: size * unit, y: size * unit)
        }
        var path = Path()
        path.addRelativeArc(
            center: CGPoint(x: 0, y: -0.45),
            radius: 0.45,
            startAngle: .degrees(198),
            delta: .degrees(225)
        )
        path.addQuadCurve(to: CGPoint(x: 0, y: 0.25), control: CGPoint(x: 0, y: -0.05))
        painter.context.stroke(
            path,
            with: .color(Color(palette.pencil)),
            style: StrokeStyle(lineWidth: 0.3, lineCap: .round)
        )
        painter.circle(CGPoint(x: 0, y: 0.72), radius: 0.17, palette.pencil)
    }

    /// 번개 마크 캔입니다. 가운데를 원점으로 그립니다.
    private func can() {
        let body = Path(roundedRect: CGRect(x: -7.5, y: -12, width: 15, height: 24), cornerRadius: 3)
        fill(body, palette.brand)
        stroke(body, palette.ink, width: 0.9)
        line(
            CGPoint(x: -6, y: -12.5),
            CGPoint(x: 6, y: -12.5),
            width: 2.6,
            color: mix(palette.paper, palette.pencil, 0.35)
        )
        fill(polygon([1.8, -8, -3.6, 1.2, -0.2, 1.2, -1.8, 8, 3.8, -1.6, 0.3, -1.6]), palette.paper)
    }

    /// 살짝 한쪽으로 처진 화가 베레모입니다. 얹힐 자리를 원점으로 그립니다. 브랜드 색을 바탕 밝기의 반대쪽으로 섞어
    /// 테마마다 바탕과 갈리게 합니다.
    private func beret() {
        let paperColor = palette.paper
        let isLight = paperColor.red + paperColor.green + paperColor.blue > 1.5
        let shade = Color.Resolved(red: isLight ? 0 : 1, green: isLight ? 0 : 1, blue: isLight ? 0 : 1)
        let felt = mix(palette.brand, shade, 0.45)
        var cap = Path()
        cap.move(to: CGPoint(x: -17, y: 1.5))
        cap.addCurve(
            to: CGPoint(x: 2, y: -10.5),
            control1: CGPoint(x: -19.5, y: -6),
            control2: CGPoint(x: -8, y: -10.5)
        )
        cap.addCurve(
            to: CGPoint(x: 17.5, y: 0.5),
            control1: CGPoint(x: 12, y: -10.5),
            control2: CGPoint(x: 20.5, y: -6)
        )
        cap.addCurve(to: CGPoint(x: -17, y: 1.5), control1: CGPoint(x: 15, y: 3.6), control2: CGPoint(x: -13, y: 4.6))
        cap.closeSubpath()
        fill(cap, felt)
        var band = Path()
        band.move(to: CGPoint(x: -15.5, y: 2))
        band.addQuadCurve(to: CGPoint(x: 16, y: 1), control: CGPoint(x: 0, y: 5))
        context.stroke(
            band,
            with: .color(Color(mix(palette.brand, shade, 0.65))),
            style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
        )
        line(CGPoint(x: 1, y: -10), CGPoint(x: 2.4, y: -14), width: 2.8, color: felt)
    }

    /// 붓입니다. 쥔 자리를 원점으로 붓털 끝이 아래(+y)로 가게 그립니다. 위로 자루, 쥔 자리 아래로 쇠테, 그 아래로 물감
    /// 묻은 붓털이 뾰족하게 모입니다.
    private func brush(_ paint: Color.Resolved) {
        line(CGPoint(x: 0, y: -brushHandleLength), CGPoint(x: 0, y: -2), width: 4, color: palette.pencil)
        line(CGPoint(x: 0, y: -2), CGPoint(x: 0, y: 4), width: 5.2, color: palette.ink)
        var bristles = Path()
        bristles.move(to: CGPoint(x: -2.8, y: 4))
        bristles.addCurve(
            to: CGPoint(x: 0, y: brushTipLength),
            control1: CGPoint(x: -4.4, y: 8.5),
            control2: CGPoint(x: -2, y: 12.5)
        )
        bristles.addCurve(
            to: CGPoint(x: 2.8, y: 4),
            control1: CGPoint(x: 2, y: 12.5),
            control2: CGPoint(x: 4.4, y: 8.5)
        )
        bristles.closeSubpath()
        fill(bristles, paint)
        stroke(bristles, palette.pencil, width: 0.8)
    }
}

/// 꼭짓점 좌표(x, y 차례)로 닫힌 다각형을 만듭니다.
private func polygon(_ xy: [Double]) -> Path {
    var path = Path()
    path.move(to: CGPoint(x: xy[0], y: xy[1]))
    for index in stride(from: 2, to: xy.count, by: 2) { path.addLine(to: CGPoint(x: xy[index], y: xy[index + 1])) }
    path.closeSubpath()
    return path
}
