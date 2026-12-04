import SwiftUI

// 도화지 한 장의 그림입니다. 그림의 자리와 굵기는 도화지 격자 안에서 한 번씩만 쓰는 연출 수치입니다.

/// 그림 cue의 획을 긋는 동작이 시작된 뒤 흐른 시간입니다. 다 그렸으면 +∞, 시작 전이면 -∞입니다.
typealias ChatRealtimeImagePainted = (ChatRealtimeImageCue) -> Double

private typealias Choreography = ChatRealtimeImageChoreography

private enum PaintingShape {
    static let sheetRect = CGRect(x: 0, y: 0, width: Choreography.paperGrid, height: Choreography.gridHeight)
    static let sheet = Path(roundedRect: sheetRect, cornerRadius: 4, style: .circular)
    /// 창틀 안쪽입니다. 밤은 이 안에만 칠합니다.
    static let pane: Path = {
        var path = Path()
        path.move(to: CGPoint(x: 10, y: 53))
        path.addLine(to: CGPoint(x: 10, y: 26))
        path.addCurve(to: CGPoint(x: 28, y: 10), control1: CGPoint(x: 10, y: 16), control2: CGPoint(x: 18, y: 10))
        path.addCurve(to: CGPoint(x: 46, y: 26), control1: CGPoint(x: 38, y: 10), control2: CGPoint(x: 46, y: 16))
        path.addLine(to: CGPoint(x: 46, y: 53))
        path.closeSubpath()
        return path
    }()
    static let moon = circle(Choreography.moonAt, Choreography.moonRadius)
    static let moonShadow = circle(Choreography.moonShadowAt, Choreography.moonShadowRadius)
    static let outsideMoon: Path = {
        var path = Path(sheetRect)
        path.addPath(moon)
        return path
    }()
    static let lashTicks = [0.25, 0.5, 0.78]

    private static func circle(_ center: StagePoint, _ radius: Double) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }
}

extension GraphicsContext {
    /// 도화지 한 장을 격자 좌표로 그립니다. 종이 위에 밤 창가에서 달을 보는 인물을 `painted`만큼 쌓아 그립니다.
    /// 밑칠, 밑그림, 인물, 마무리 순서로 겹쳐 아래 층의 회색 위에 위 층의 선과 옅은 초록이 얹힙니다. 빛이 종이 밖으로
    /// 새지 않게 층은 종이 안으로 자르고, 테두리는 맨 위에 다시 긋습니다.
    func drawPainting(_ palette: StagePalette, painted: ChatRealtimeImagePainted) {
        func progress(_ cue: ChatRealtimeImageCue) -> Double {
            StageCurve.clamp(painted(cue) / Double(Choreography.cueMillis(cue)))
        }
        let paper = palette.paper
        fill(PaintingShape.sheet, with: paper.shading)
        var sheet = self
        sheet.clip(to: PaintingShape.sheet)
        sheet.drawNight(palette, progress: progress(.night))
        let sketch = paper.mixed(with: palette.pencil, 0.55)
        let outlines: [(ChatRealtimeImageCue, StageBrushPath)] = [
            (.window, Choreography.window),
            (.mullionV, Choreography.mullionV),
            (.mullionH, Choreography.mullionH),
            (.outline, Choreography.outline),
        ]
        for (cue, brushPath) in outlines {
            sheet.drawStroke(
                brushPath,
                progress: progress(cue),
                width: 1.1,
                color: sketch,
                pressure: StagePressure.pencil
            )
        }
        sheet.drawStroke(
            Choreography.hair,
            progress: progress(.hair),
            width: 6.5,
            color: paper.mixed(with: palette.pencil, 0.8),
            pressure: StagePressure.brush
        )
        sheet.drawStroke(
            Choreography.face,
            progress: progress(.face),
            width: 1.4,
            color: palette.pencil,
            pressure: StagePressure.pencil
        )
        sheet.drawEye(palette, elapsed: painted(.eye))
        sheet.drawBeam(palette, progress: progress(.beam))
        let blush = StageCurve.easeOutBack(StageCurve.clamp(painted(.cheek) / 200))
        if blush > 0 {
            let cheek = Choreography.cheekAt
            let rect = CGRect(
                x: cheek.x - 2.6 * blush,
                y: cheek.y - 1.6 * blush,
                width: 5.2 * blush,
                height: 3.2 * blush
            )
            sheet.fill(Path(ellipseIn: rect), with: paper.mixed(with: palette.brand, 0.3).shading)
        }
        sheet.drawStroke(
            Choreography.sign,
            progress: progress(.sign),
            width: 1.1,
            color: paper.mixed(with: palette.pencil, 0.6),
            pressure: StagePressure.pencil
        )
        stroke(PaintingShape.sheet, with: palette.ink.shading, lineWidth: 1.6)
    }

    /// 넘어가는 도화지의 뒷면입니다. 무대에서 튀지 않도록 종이보다 한 톤 짙은 옅은 회색입니다.
    func drawPaperBack(_ palette: StagePalette) {
        fill(PaintingShape.sheet, with: palette.paper.mixed(with: palette.pencil, 0.14).shading)
        stroke(PaintingShape.sheet, with: palette.ink.shading, lineWidth: 1.6)
    }

    /// 창 안을 밤 색 지그재그로 쓸어 칠합니다. 달 자리는 칠하지 않고 남기고, 그 위에 살짝 비낀 원만 밤 색으로 덮여
    /// 초승달이 드러납니다.
    private func drawNight(_ palette: StagePalette, progress: Double) {
        guard progress > 0 else { return }
        let color = palette.paper.mixed(with: palette.pencil, 0.32)
        var sky = self
        sky.clip(to: PaintingShape.pane)
        sky.clip(to: PaintingShape.outsideMoon, style: FillStyle(eoFill: true))
        sky.drawStroke(Choreography.night, progress: progress, width: 16, color: color, pressure: StagePressure.flat)
        var shadow = self
        shadow.clip(to: PaintingShape.moon)
        shadow.clip(to: PaintingShape.moonShadow)
        shadow.drawStroke(Choreography.night, progress: progress, width: 16, color: color, pressure: StagePressure.flat)
    }

    /// 감은 눈을 긋고, 다 그은 순간 속눈썹을 아래로 톡톡 찍습니다.
    private func drawEye(_ palette: StagePalette, elapsed: Double) {
        let millis = Double(Choreography.cueMillis(.eye))
        drawStroke(
            Choreography.eye,
            progress: StageCurve.clamp(elapsed / millis),
            width: 1.2,
            color: palette.pencil,
            pressure: StagePressure.pencil
        )
        let grow = StageCurve.easeOutBack(StageCurve.clamp((elapsed - millis) / 120))
        guard grow > 0 else { return }
        for ratio in PaintingShape.lashTicks {
            let at = Choreography.eye.at(ratio)
            line(
                from: at.cgPoint,
                to: (at + StagePoint(x: -0.5, y: 1.6) * grow).cgPoint,
                width: 0.7,
                color: palette.pencil
            )
        }
    }

    /// 창 위쪽에서 인물 쪽으로 쏟아지는 달빛입니다. 붓털 끝이 내려가는 높이까지 띠를 한 번에 채워 겹친 자리만
    /// 진해지지 않게 합니다.
    private func drawBeam(_ palette: StagePalette, progress: Double) {
        guard progress > 0 else { return }
        let top = Choreography.beamTop
        let bottom = Choreography.beamBottom
        let left = top.left + (bottom.left - top.left) * progress
        let right = top.right + (bottom.right - top.right) * progress
        var beam = Path()
        beam.move(to: top.left.cgPoint)
        beam.addLine(to: top.right.cgPoint)
        beam.addLine(to: right.cgPoint)
        beam.addLine(to: left.cgPoint)
        beam.closeSubpath()
        let brand = palette.brand
        fill(beam, with: brand.withOpacity(Double(brand.opacity) * 0.12).shading)
    }
}
