import ManyakDesignSystem
import SwiftUI

/// 실시간 이미지를 기다리는 4:3 장면 자리입니다. 마스코트가 화가 베레모를 쓰고 붓으로 4:3 가로 도화지에 창가 인물화
/// 한 장을 천천히 그립니다. 안무는 `ChatRealtimeImageChoreography`가 정하고 여기서는 그리기만 합니다. 장식이라
/// 보조 기술에 읽히지 않습니다.
///
/// 받은 프레임을 그대로 쓰되 안의 연기는 줄여 대화 흐름에서 튀지 않게 합니다. 바탕 점은 줄이지 않습니다. 동작
/// 줄이기에서는 완성한 그림을 올려다보는 장면에 멈춥니다.
struct ChatRealtimeImageStage: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            ChatRealtimeImageFrame(
                millis: reduceMotion
                    ? ChatRealtimeImageChoreography.stillMillis
                    : max(Int(timeline.date.timeIntervalSince(start) * 1000), 0)
            )
        }
        .background(theme.colors.backgroundNeutral.opacity(0.6))
        .clipShape(theme.shapes.overlay)
        .accessibilityHidden(true)
    }
}

/// 무대가 시작된 뒤 `millis`에 보이는 한 장면입니다.
struct ChatRealtimeImageFrame: View {
    @Environment(\.manyakTheme) private var theme
    let millis: Int

    private static let contentScale = 0.72

    var body: some View {
        Canvas { context, size in
            let palette = StagePalette(theme.colors, in: context.environment)
            context.drawStageDots(
                palette.ink.withOpacity(0.25),
                gap: theme.sizes.generationDotGap,
                radius: theme.sizes.generationDotRadius,
                size: size
            )
            var scene = context
            scene.translateBy(x: size.width / 2, y: size.height / 2)
            scene.scaleBy(x: Self.contentScale, y: Self.contentScale)
            scene.translateBy(x: -size.width / 2, y: -size.height / 2)
            RealtimeImageScene(context: scene, unit: size.width, palette: palette).draw(millis: millis)
        }
    }
}

/// 무대 폭을 `unit`으로 둔 좌표계에 장면 한 프레임을 그립니다.
private struct RealtimeImageScene {
    private typealias Choreography = ChatRealtimeImageChoreography

    let context: GraphicsContext
    let unit: Double
    let palette: StagePalette

    private var paperTopLeft: StagePoint { StagePoint(x: Choreography.paperLeft, y: Choreography.paperTop) }
    private var paperTopCenter: StagePoint {
        StagePoint(x: (Choreography.paperLeft + Choreography.paperRight) / 2, y: Choreography.paperTop)
    }

    /// 이젤과 도화지, 물그릇, 마스코트, 베레모와 붓, 막에 맞는 소품을 차례로 얹습니다.
    func draw(millis: Int) {
        let moment = Choreography.moment(at: millis)
        let act = moment.act
        let actMillis = moment.actMillis
        let pose = moment.pose
        drawEasel()
        drawEaselPaper(act, actMillis: actMillis)
        drawWater()
        // 도화지 위에 올라서 있을 때는 바닥 그림자가 허공에 뜬 것처럼 보여 도화지 가까이에서 옅게 지웁니다.
        let shadow = StageCurve.clamp(
            (Choreography.paperLeft - 0.01 - (pose.x + Choreography.mascotHalfWidth)) / 0.05
        )
        MascotDrawing.drawShadow(
            pose,
            in: context,
            unit: unit,
            mascotSize: Choreography.mascotSize,
            floor: Choreography.floor,
            color: Color(palette.ink.withOpacity(shadow))
        )
        MascotDrawing.draw(
            pose,
            in: context,
            feet: CGPoint(x: pose.x * unit, y: pose.y * unit),
            size: Choreography.mascotSize * unit,
            color: Color(palette.brand),
            eyeOpenness: StageCurve.blinkOpenness(millis) * (1 - 0.9 * pose.squint)
        )
        drawGear(act, actMillis: actMillis, pose: pose)
        drawBowl()
        switch act {
        case .wash:
            drawSpeedLines(actMillis: actMillis, pose: pose)
        case .relief:
            drawRelief(actMillis: actMillis, pose: pose)
            drawSplash(progress: Choreography.cueProgress(.rinse1, actMillis: actMillis))
        case .daydream:
            drawDaydream(actMillis: actMillis)
            drawSplash(progress: Choreography.cueProgress(.rinse2, actMillis: actMillis))
        case .pageTurn:
            drawSplash(progress: Choreography.cueProgress(.rinse3, actMillis: actMillis))
        case .showcase:
            drawSparkles(actMillis: actMillis)
        case .gearUp, .sketch, .figure, .finish:
            break
        }
    }

    /// 도화지 격자 좌표계로 옮겨 그립니다. 무대의 `anchor` 자리에 격자의 `anchorGrid` 자리가 오도록 놓고 그 자리를
    /// 축으로 늘립니다. 배율 1은 이젤 도화지 크기입니다.
    private func onGrid(
        anchor: StagePoint,
        anchorGrid: StagePoint,
        scaleY: Double,
        in base: GraphicsContext,
        _ draw: (GraphicsContext) -> Void
    ) {
        let cell = Choreography.paperWidth / Choreography.paperGrid * unit
        var grid = base
        grid.translateBy(x: anchor.x * unit, y: anchor.y * unit)
        grid.scaleBy(x: cell, y: cell * scaleY)
        grid.translateBy(x: -anchorGrid.x, y: -anchorGrid.y)
        draw(grid)
    }

    /// 무대의 `at` 자리로 옮겨 `angle`만큼 돌리고 심벌 viewport 단위로 늘린 뒤 그립니다. 마스코트가 든 소품을 몸과
    /// 같은 크기로 그릴 때 씁니다.
    private func inViewport(at: StagePoint, angle: Double, scaleX: Double, _ draw: (GraphicsContext) -> Void) {
        let cell = Choreography.mascotSize * unit / MascotDrawing.viewport
        var viewport = context
        viewport.translateBy(x: at.x * unit, y: at.y * unit)
        viewport.rotate(by: .degrees(angle))
        viewport.scaleBy(x: cell * scaleX, y: cell)
        draw(viewport)
    }

    /// 이젤 다리와 받침입니다. 종이를 넘겨도 이젤은 남습니다.
    private func drawEasel() {
        let left = Choreography.paperLeft
        let right = Choreography.paperRight
        let floor = Choreography.floor
        let ledge = Choreography.paperBottom - 0.004
        let ink = palette.ink
        context.stageLine(
            from: StagePoint(x: left + 0.07, y: ledge),
            to: StagePoint(x: left + 0.045, y: floor + 0.004),
            width: 0.007,
            color: ink,
            unit: unit
        )
        context.stageLine(
            from: StagePoint(x: right - 0.07, y: ledge),
            to: StagePoint(x: right - 0.045, y: floor + 0.004),
            width: 0.007,
            color: ink,
            unit: unit
        )
        context.stageLine(
            from: StagePoint(x: left + 0.02, y: ledge),
            to: StagePoint(x: right - 0.02, y: ledge),
            width: 0.01,
            color: ink,
            unit: unit
        )
    }

    /// 이젤에 놓인 도화지입니다. 지난 막까지 그린 층 위에 지금 막의 획을 그린 만큼 얹습니다. 종이를 넘기는 막에서는
    /// 밑의 새 종이 위로 다 그린 종이가 위쪽 가장자리를 축으로 넘어가며 뒷면을 보이고 옅어집니다.
    private func drawEaselPaper(_ act: ChatRealtimeImageAct, actMillis: Int) {
        let palette = self.palette
        guard act == .pageTurn else {
            onGrid(anchor: paperTopLeft, anchorGrid: .zero, scaleY: 1, in: context) { grid in
                grid.drawPainting(palette) { cue in Choreography.painted(cue, act: act, actMillis: actMillis) }
            }
            return
        }
        onGrid(anchor: paperTopLeft, anchorGrid: .zero, scaleY: 1, in: context) { grid in
            grid.drawPainting(palette) { _ in -.infinity }
        }
        let turn = StageCurve.smooth(Choreography.cueProgress(.turn, actMillis: actMillis) / 0.9)
        let fold = cos(.pi * turn)
        let front = fold >= 0
        let lifted = paperTopCenter - StagePoint(x: 0, y: 0.015 * sin(.pi * turn))
        context.withAlpha(1 - StageCurve.smooth((turn - 0.55) / 0.4)) { faded in
            onGrid(
                anchor: lifted,
                anchorGrid: StagePoint(x: Choreography.paperGrid / 2, y: 0),
                scaleY: front ? max(fold, 0.02) : min(fold, -0.02),
                in: faded
            ) { grid in
                if front {
                    grid.drawPainting(palette) { _ in .infinity }
                } else {
                    grid.drawPaperBack(palette)
                }
            }
        }
    }

    /// 물그릇의 물 표면입니다. 붓보다 먼저 그려 붓털 끝이 물 위에 비치게 합니다.
    private func drawWater() {
        let halfWidth = Choreography.bowlHalfWidth * 0.88 * unit
        let depth = 0.004 * unit
        let rect = CGRect(
            x: Choreography.bowlX * unit - halfWidth,
            y: (Choreography.bowlRim + 0.002) * unit - depth,
            width: halfWidth * 2,
            height: depth * 2
        )
        context.fill(Path(ellipseIn: rect), with: palette.paper.mixed(with: palette.pencil, 0.18).shading)
    }

    /// 발치의 얕은 물그릇 몸통입니다. 붓 뒤에 그려 헹구는 붓털 끝이 물에 잠겨 가려지게 합니다.
    private func drawBowl() {
        let half = Choreography.bowlHalfWidth
        let bowlX = Choreography.bowlX
        let rim = Choreography.bowlRim
        let floor = Choreography.floor
        func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * unit, y: y * unit) }
        var bowl = Path()
        bowl.move(to: at(bowlX - half, rim))
        bowl.addQuadCurve(to: at(bowlX - half * 0.55, floor), control: at(bowlX - half * 0.9, floor))
        bowl.addLine(to: at(bowlX + half * 0.55, floor))
        bowl.addQuadCurve(to: at(bowlX + half, rim), control: at(bowlX + half * 0.9, floor))
        bowl.closeSubpath()
        context.fill(bowl, with: palette.paper.mixed(with: palette.ink, 0.35).shading)
        context.stageLine(
            from: StagePoint(x: bowlX - half, y: rim),
            to: StagePoint(x: bowlX + half, y: rim),
            width: 0.004,
            color: palette.ink,
            unit: unit
        )
    }

    /// 붓털 물감을 테마 색으로 바꿉니다. 밑그림은 연필 회색, 밑칠과 인물은 회색, 마무리는 옅은 초록입니다.
    private func paint(_ paint: ChatRealtimeImagePaint) -> Color.Resolved {
        switch paint {
        case .pencil: palette.paper.mixed(with: palette.pencil, 0.55)
        case .gray: palette.paper.mixed(with: palette.pencil, 0.32)
        case .green: palette.paper.mixed(with: palette.brand, 0.45)
        }
    }

    /// 붓 회전에서 붓털이 휘는 정도입니다. 끌릴 만큼 살짝 기울 때만 휘고, 치켜들거나 돌릴 때는 곧게 둡니다.
    private func bend(_ brush: Double) -> Double {
        -StageCurve.clamp(brush / 25, -1, 1) * (1 - StageCurve.clamp((abs(brush) - 30) / 20))
    }

    /// 화가 베레모와 붓입니다. 준비 막에서 베레모는 하늘에서 흔들리며 떨어져 머리에 얹히고, 바닥에 누운 붓은 점프에
    /// 맞춰 한 바퀴 돌며 손에 들어옵니다. 그 뒤로 붓은 몸을 따라 기울고, 자세의 붓 회전만큼 쥔 자리를 축으로 더
    /// 돌며, 누르면 붓털이 퍼지고 끌리면 휩니다.
    private func drawGear(_ act: ChatRealtimeImageAct, actMillis: Int, pose: MascotPose) {
        let size = Choreography.mascotSize
        let gearingUp = act == .gearUp
        let fall = gearingUp ? Choreography.cueProgress(.hat, actMillis: actMillis) : 1
        let hat = StagePoint(pose.point(on: MascotDrawing.hatAnchor, size: size))
        inViewport(
            at: StagePoint(x: hat.x, y: hat.y - 0.62 * (1 - fall * fall)),
            angle: MascotDrawing.hatTilt + pose.rotation + 22 * sin(fall * .pi * 2.5) * (1 - fall),
            scaleX: pose.scaleX
        ) { hatContext in
            MascotDrawing.drawBeret(
                in: hatContext,
                felt: Color(palette.pencil),
                band: Color(palette.pencil.mixed(with: palette.shade, 0.35))
            )
        }

        let held = StagePoint(pose.point(on: MascotDrawing.brushGrip, size: size))
        let heldAngle = MascotDrawing.brushTilt + pose.rotation + pose.brush
        let catchMillis = Double(Choreography.cueMillis(.brush)) * Choreography.brushCatch
        let flight =
            gearingUp
            ? StageCurve.clamp(Double(actMillis - Choreography.cueStart(.brush)) / catchMillis) : 1
        let floorGrip = Choreography.brushOnFloor
        let grip =
            flight >= 1
            ? held : floorGrip + (held - floorGrip) * flight - StagePoint(x: 0, y: 0.08 * sin(.pi * flight))
        let angle = flight >= 1 ? heldAngle : -450 + (heldAngle + 450) * flight
        let color = paint(Choreography.paint(act, actMillis: actMillis))
        let bristleBend = bend(pose.brush)
        inViewport(at: grip, angle: angle, scaleX: 1) { brushContext in
            MascotDrawing.drawBrush(
                in: brushContext,
                handle: Color(palette.pencil),
                ferrule: Color(palette.ink),
                paint: Color(color),
                press: pose.press,
                bend: bristleBend
            )
        }
    }

    /// 소품을 몸에 붙여 그릴 때 쓰는 몸 가운데입니다.
    private func center(of pose: MascotPose) -> StagePoint {
        StagePoint(x: pose.x, y: pose.y - Choreography.mascotHeight * pose.scaleY * 0.55)
    }

    /// 지그재그로 쓸어 칠하는 동안 마스코트 뒤로 짧은 속도 선이 따라붙습니다.
    private func drawSpeedLines(actMillis: Int, pose: MascotPose) {
        let progress = Choreography.cueProgress(.night, actMillis: actMillis)
        guard progress > 0.04 && progress < 0.96 else { return }
        let along = Choreography.night.at(progress) - Choreography.night.at(progress - 0.06)
        let back = -along / (along.length > 0 ? along.length : 1)
        let middle = center(of: pose)
        for side in [-1.0, 1.0] {
            let start = middle + back * 0.07 + StagePoint(x: -back.y, y: back.x) * (side * 0.022)
            context.stageLine(from: start, to: start + back * 0.03, width: 0.006, color: palette.ink, unit: unit)
        }
    }

    /// 붓을 헹구는 동안 물그릇에서 물방울이 세 번 튀어 오릅니다.
    private func drawSplash(progress: Double) {
        let color = palette.paper.mixed(with: palette.pencil, 0.35)
        for (index, side) in [-1.0, 1.0, 0.4].enumerated() {
            let ratio = StageCurve.clamp((progress - 0.25 - Double(index) * 0.12) / 0.4)
            guard ratio > 0 && ratio < 1 else { continue }
            let at = StagePoint(
                x: Choreography.bowlX + side * 0.02 * ratio,
                y: Choreography.bowlRim - 0.035 * 4 * ratio * (1 - ratio)
            )
            fillCircle(at, radius: 0.0035 * (1 - 0.5 * ratio), color: color)
        }
    }

    /// 완성한 그림을 감상하는 동안 도화지 네 모서리에 반짝임이 차례로 튀어나왔다 사라집니다.
    private func drawSparkles(actMillis: Int) {
        let corners = [
            StagePoint(x: Choreography.paperLeft - 0.012, y: Choreography.paperTop - 0.012),
            StagePoint(x: Choreography.paperRight + 0.012, y: Choreography.paperTop + 0.03),
            StagePoint(x: Choreography.paperRight + 0.008, y: Choreography.paperBottom - 0.02),
            StagePoint(x: Choreography.paperLeft - 0.01, y: Choreography.paperBottom - 0.05),
        ]
        for (index, at) in corners.enumerated() {
            let elapsed = Double(actMillis - Choreography.cueStart(.showcase) - index * 90)
            let size =
                StageCurve.easeOutBack(StageCurve.clamp(elapsed / 220))
                * (1 - StageCurve.smooth((elapsed - 380) / 180))
            guard size > 0 else { continue }
            let reach = 0.018 * size
            let pencil = palette.pencil
            context.stageLine(
                from: at - StagePoint(x: reach, y: 0),
                to: at + StagePoint(x: reach, y: 0),
                width: 0.005,
                color: pencil,
                unit: unit
            )
            context.stageLine(
                from: at - StagePoint(x: 0, y: reach),
                to: at + StagePoint(x: 0, y: reach),
                width: 0.005,
                color: pencil,
                unit: unit
            )
        }
    }

    /// 휴 하고 안도하는 동안 머리 옆으로 땀방울이 흘러 떨어지고, 반대쪽으로 입김이 물결치며 흩어집니다.
    private func drawRelief(actMillis: Int, pose: MascotPose) {
        let elapsed = actMillis - Choreography.cueStart(.exhale)
        let halfWidth = Choreography.mascotHalfWidth * pose.scaleX
        if (41..<760).contains(elapsed) {
            drawSweat(elapsed: Double(elapsed), pose: pose, halfWidth: halfWidth)
        }
        let puff = Double(elapsed - 180) / 700
        guard puff > 0 && puff < 1 else { return }
        let x = pose.x - halfWidth - 0.012 - 0.05 * StageCurve.smooth(puff)
        let y = pose.y - Choreography.mascotHeight * 0.42 - 0.012 * puff
        let width = 0.04 * (1 - 0.4 * puff)
        let breath = palette.ink.withOpacity(sin(.pi * puff))
        func at(_ px: Double, _ py: Double) -> CGPoint { CGPoint(x: px * unit, y: py * unit) }
        var wave = Path()
        wave.move(to: at(x, y))
        wave.addCurve(
            to: at(x - width * 0.75, y),
            control1: at(x - width * 0.25, y - 0.012),
            control2: at(x - width * 0.5, y + 0.012)
        )
        wave.addQuadCurve(to: at(x - width, y - 0.002), control: at(x - width * 0.9, y - 0.008))
        context.stroke(wave, with: breath.shading, style: StrokeStyle(lineWidth: 0.006 * unit, lineCap: .round))
        fillCircle(StagePoint(x: x - width * 1.2, y: y - 0.016), radius: 0.004, color: breath)
        fillCircle(StagePoint(x: x - width * 1.45, y: y - 0.03), radius: 0.0028, color: breath)
    }

    private func drawSweat(elapsed: Double, pose: MascotPose, halfWidth: Double) {
        let top = pose.y - Choreography.mascotHeight * pose.scaleY
        let appear = StageCurve.easeOutBack(StageCurve.clamp((elapsed - 40) / 160))
        let slide = 0.02 * StageCurve.smooth((elapsed - 120) / 380)
        let fall = max(elapsed - 520, 0) / 240
        let drop = 0.012 * appear * (1 - 0.5 * fall) * unit
        guard drop > 0 else { return }
        let x = (pose.x + halfWidth + 0.014 + 0.01 * fall) * unit
        let y = (top + 0.035 + slide + 0.06 * fall * fall) * unit
        var sweat = Path()
        sweat.move(to: CGPoint(x: x, y: y - drop * 2.3))
        sweat.addQuadCurve(to: CGPoint(x: x + drop, y: y), control: CGPoint(x: x + drop * 1.1, y: y - drop * 0.6))
        sweat.addRelativeArc(center: CGPoint(x: x, y: y), radius: drop, startAngle: .zero, delta: .degrees(180))
        sweat.addQuadCurve(to: CGPoint(x: x, y: y - drop * 2.3), control: CGPoint(x: x - drop * 1.1, y: y - drop * 0.6))
        context.fill(sweat, with: palette.paper.mixed(with: palette.pencil, 0.35).shading)
    }

    /// 생각 점의 자리(머리 꼭대기에서), 반지름, 떠오르는 시점(고민 동작의 비율)입니다.
    private struct ThoughtDot {
        let offset: StagePoint
        let radius: Double
        let at: Double
    }

    private static let thoughtDots = [
        ThoughtDot(offset: StagePoint(x: 0.06, y: -0.016), radius: 0.006, at: 0.2),
        ThoughtDot(offset: StagePoint(x: 0.082, y: -0.046), radius: 0.008, at: 0.45),
        ThoughtDot(offset: StagePoint(x: 0.108, y: -0.086), radius: 0.011, at: 0.7),
    ]

    /// 도화지를 올려다보며 고민하는 동안 머리 위로 생각 점이 하나씩 떠오르고, 번뜩이는 순간 점이 사라지며 느낌표가
    /// 튀어나옵니다.
    private func drawDaydream(actMillis: Int) {
        let head = StagePoint(x: Choreography.home.x, y: Choreography.floor - Choreography.mascotHeight)
        let idea = Double(actMillis - Choreography.cueStart(.idea))
        let vanish = 1 - StageCurve.clamp(idea / 150)
        let ponder = Double(actMillis - Choreography.cueStart(.ponder))
        let ponderMillis = Double(Choreography.cueMillis(.ponder))
        for dot in Self.thoughtDots {
            let pop = StageCurve.easeOutBack(StageCurve.clamp((ponder - dot.at * ponderMillis) / 220))
            let radius = dot.radius * pop * vanish
            if radius > 0 { fillCircle(head + dot.offset, radius: radius, color: palette.ink) }
        }
        guard idea >= 0 else { return }
        let size =
            StageCurve.easeOutBack(StageCurve.clamp(idea / 220)) * (1 - StageCurve.smooth((idea - 400) / 200))
        guard size > 0 else { return }
        let pencil = palette.pencil
        let mark = head + StagePoint(x: 0.1, y: -0.1)
        context.stageLine(
            from: mark - StagePoint(x: 0, y: 0.032 * size),
            to: mark + StagePoint(x: 0, y: 0.004 * size),
            width: 0.013 * size,
            color: pencil,
            unit: unit
        )
        fillCircle(mark + StagePoint(x: 0, y: 0.022 * size), radius: 0.0075 * size, color: pencil)
        let base = mark - StagePoint(x: 0, y: 0.008)
        for degrees in [-50.0, 0, 50] {
            let angle = StageCurve.radians(degrees - 90)
            let direction = StagePoint(x: cos(angle), y: sin(angle))
            context.stageLine(
                from: base + direction * (0.045 * size),
                to: base + direction * (0.061 * size),
                width: 0.006 * size,
                color: pencil,
                unit: unit
            )
        }
    }

    /// 무대 좌표의 원을 칠합니다. 자리와 반지름은 무대 폭 단위입니다.
    private func fillCircle(_ center: StagePoint, radius: Double, color: Color.Resolved) {
        let rect = CGRect(
            x: (center.x - radius) * unit,
            y: (center.y - radius) * unit,
            width: radius * 2 * unit,
            height: radius * 2 * unit
        )
        context.fill(Path(ellipseIn: rect), with: color.shading)
    }
}
