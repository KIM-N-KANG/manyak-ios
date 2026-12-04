import ManyakDesignSystem
import SwiftUI

/// 스토리 완성 중 표지입니다. 빈 표지 바탕에 옅은 점을 깔고, 로고 마스코트가 키워드와 스토리라인을 고르고, 에너지
/// 드링크를 마시고 원고를 쓰고, 베레모를 쓰고 붓으로 인물화를 그린 뒤 뛰어다니는 막을 사이사이 쉬어 가며 이어서
/// 연기합니다. 안무는 `StoryCompleting`이 정하고 여기서는 그리기만 합니다.
///
/// 모든 소품을 표지 폭에 대한 비율로 그려 표지 폭이 바뀌어도 같은 구도로 남습니다. 동작 줄이기에서는 첫 장면에
/// 멈춥니다. 장식이라 보조 기술에는 카드의 상태 문구만 읽힙니다.
struct StoryCompletingStage: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            let millis = reduceMotion ? 0 : max(Int(timeline.date.timeIntervalSince(start) * 1000), 0)
            Canvas { context, size in
                let painter = StagePainter(
                    context: context,
                    unit: size.width,
                    palette: StagePalette(colors: theme.colors, environment: context.environment)
                )
                painter.dots(size: size, gap: theme.sizes.generationDotGap, radius: theme.sizes.generationDotRadius)
                painter.drawScene(millis: millis)
            }
        }
        .accessibilityHidden(true)
    }
}

/// 무대가 쓰는 테마 색입니다. `pencil`은 연필 선처럼 종이 위에서 또렷해야 하는 회색입니다.
struct StagePalette {
    let brand: Color.Resolved
    let paper: Color.Resolved
    let ink: Color.Resolved
    let key: Color.Resolved
    let pencil: Color.Resolved

    init(colors: ManyakColors, environment: EnvironmentValues) {
        brand = colors.brand.resolve(in: environment)
        paper = colors.surfaceRaised.resolve(in: environment)
        ink = colors.borderStrong.resolve(in: environment)
        key = colors.border.resolve(in: environment)
        pencil = colors.textSubtlest.resolve(in: environment)
    }
}

/// 두 색을 sRGB 값 그대로 섞습니다. 웹, Android 무대와 같은 색이 나오도록 지각 색 공간을 거치지 않습니다.
func mix(_ from: Color.Resolved, _ to: Color.Resolved, _ amount: Double) -> Color.Resolved {
    let amount = Float(amount)
    return Color.Resolved(
        red: from.red + (to.red - from.red) * amount,
        green: from.green + (to.green - from.green) * amount,
        blue: from.blue + (to.blue - from.blue) * amount,
        opacity: from.opacity + (to.opacity - from.opacity) * amount
    )
}

func faded(_ color: Color.Resolved, _ alpha: Double) -> Color.Resolved {
    var color = color
    color.opacity *= Float(alpha)
    return color
}

/// 무대 그리기 도구입니다. 좌표는 따로 적지 않으면 표지 폭을 1로 둔 값이고 `unit`을 곱해 점으로 바꿉니다.
struct StagePainter {
    var context: GraphicsContext
    let unit: Double
    let palette: StagePalette

    // MARK: 변환

    func transformed(_ apply: (inout GraphicsContext) -> Void) -> StagePainter {
        var copy = self
        apply(&copy.context)
        return copy
    }

    /// 점 좌표 `pivot`을 축으로 늘립니다. 0 이하면 그리지 않습니다.
    func scaled(_ scale: Double, pivot: CGPoint, _ draw: (StagePainter) -> Void) {
        scaled(x: scale, y: scale, pivot: pivot, draw)
    }

    func scaled(x: Double, y: Double, pivot: CGPoint, _ draw: (StagePainter) -> Void) {
        guard x > 0, y > 0 else { return }
        draw(
            transformed {
                $0.translateBy(x: pivot.x, y: pivot.y)
                $0.scaleBy(x: x, y: y)
                $0.translateBy(x: -pivot.x, y: -pivot.y)
            }
        )
    }

    func translated(x: Double = 0, y: Double = 0, _ draw: (StagePainter) -> Void) {
        draw(transformed { $0.translateBy(x: x, y: y) })
    }

    /// 소품 묶음을 한 장으로 그린 뒤 투명도를 입힙니다. 겹치는 붓질과 둥근 선 끝을 각각 반투명하게 그리면 겹친 자리만
    /// 진해지므로 소품은 불투명하게 그리고 투명도는 여기서 한 번에 줍니다.
    func withAlpha(_ alpha: Double, _ draw: (StagePainter) -> Void) {
        guard alpha > 0 else { return }
        guard alpha < 1 else { return draw(self) }
        var outer = context
        outer.opacity = alpha
        outer.drawLayer { layer in
            var layer = layer
            layer.opacity = 1
            draw(StagePainter(context: layer, unit: unit, palette: palette))
        }
    }

    /// 무대의 `at` 자리로 옮겨 `angle`만큼 돌리고 심벌 viewport 단위로 늘립니다. 마스코트가 든 소품을 몸과 같은 크기로
    /// 그릴 때 씁니다.
    func inViewport(_ at: CGPoint, angle: Double, scaleX: Double = 1, _ draw: (StagePainter) -> Void) {
        let cell = CompletingStage.mascotSize * unit / MascotDrawing.viewport
        draw(
            transformed {
                $0.translateBy(x: at.x * unit, y: at.y * unit)
                $0.rotate(by: .degrees(angle))
                $0.scaleBy(x: cell * scaleX, y: cell)
            }
        )
    }

    // MARK: 도형

    /// 현재 좌표계 그대로 끝이 둥근 직선을 긋습니다.
    func line(_ from: CGPoint, _ to: CGPoint, width: Double, color: Color.Resolved) {
        var path = Path()
        path.move(to: from)
        path.addLine(to: to)
        context.stroke(path, with: .color(Color(color)), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    /// 표지 폭 단위 직선입니다.
    func stageLine(_ from: CGPoint, _ to: CGPoint, width: Double, color: Color.Resolved) {
        line(from * unit, to * unit, width: width * unit, color: color)
    }

    func fill(_ path: Path, _ color: Color.Resolved) {
        context.fill(path, with: .color(Color(color)))
    }

    func stroke(_ path: Path, _ color: Color.Resolved, width: Double, round: Bool = false) {
        let style =
            round
            ? StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)
            : StrokeStyle(lineWidth: width)
        context.stroke(path, with: .color(Color(color)), style: style)
    }

    func circle(_ center: CGPoint, radius: Double, _ color: Color.Resolved) {
        guard radius > 0 else { return }
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        fill(Path(ellipseIn: rect), color)
    }

    /// 원고, 키보드, 카드, 칩이 함께 쓰는 종이입니다. 다크 테마에서도 바탕과 갈리도록 진한 경계로 두릅니다.
    func card(
        _ rect: CGRect,
        outline: Color.Resolved? = nil,
        fill paperFill: Color.Resolved? = nil,
        corner: Double = 0.04
    ) {
        let scaled = CGRect(
            x: rect.minX * unit,
            y: rect.minY * unit,
            width: rect.width * unit,
            height: rect.height * unit
        )
        let path = Path(roundedRect: scaled, cornerRadius: corner * unit)
        fill(path, paperFill ?? palette.paper)
        stroke(path, outline ?? palette.ink, width: 0.008 * unit)
    }

    /// 네 갈래로 뻗은 반짝임 별을 현재 좌표계에 칠합니다.
    func sparkle(_ at: CGPoint, radius: Double, _ color: Color.Resolved) {
        guard radius > 0 else { return }
        var path = Path()
        for corner in 0..<8 {
            let reach = corner.isMultiple(of: 2) ? radius : radius * 0.28
            let angle = Double(corner) * .pi / 4
            let point = CGPoint(x: at.x + sin(angle) * reach, y: at.y - cos(angle) * reach)
            if corner == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        fill(path, color)
    }

    // MARK: 바탕과 그림자

    /// 무대 바탕에 옅은 점을 고르게 깝니다. 장면이 바쁘므로 바탕은 가만히 둡니다.
    func dots(size: CGSize, gap: Double, radius: Double) {
        let columns = Int(size.width / gap)
        let rows = Int(size.height / gap)
        let left = (size.width - Double(columns) * gap) / 2
        let top = (size.height - Double(rows) * gap) / 2
        var path = Path()
        for row in 0...rows {
            for column in 0...columns {
                let center = CGPoint(x: left + Double(column) * gap, y: top + Double(row) * gap)
                path.addEllipse(
                    in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                )
            }
        }
        fill(path, faded(palette.ink, 0.25))
    }

    /// 바닥에 깔리는 그림자입니다. 높이 뜰수록 작고 옅어집니다.
    func shadow(_ pose: MascotPose) {
        let size = CompletingStage.mascotSize
        let height = clamp((CompletingStage.floor - pose.y) / 0.9)
        let width = size * 0.62 * (1 - 0.5 * height) * pose.scaleX * unit
        let depth = 0.1 * size * unit
        let rect = CGRect(
            x: pose.x * unit - width / 2,
            y: CompletingStage.floor * unit - depth / 2,
            width: width,
            height: depth
        )
        fill(Path(ellipseIn: rect), faded(palette.brand, 0.16 * (1 - 0.7 * height)))
    }

    // MARK: 장면

    func drawScene(millis: Int) {
        let moment = StoryCompleting.moment(at: millis)
        let pose = moment.pose
        switch moment.act {
        case .keywords: drawKeywordChips(moment.actMillis)
        case .storyline: drawStorylines(moment.actMillis)
        case .typing: drawManuscript(moment.actMillis)
        case .painting: drawEasel(moment.actMillis)
        default: break
        }
        // 칩을 밟고 있을 때는 바닥 그림자가 허공에 뜬 것처럼 보여 두지 않습니다.
        if moment.act != .keywords { shadow(pose) }
        MascotDrawing.draw(
            pose,
            in: context,
            feet: CGPoint(x: pose.x * unit, y: pose.y * unit),
            size: CompletingStage.mascotSize * unit,
            color: Color(palette.brand),
            eyeOpenness: blinkOpenness(millis) * (1 - 0.9 * pose.squint)
        )
        if moment.act == .painting { drawPainterGear(moment.actMillis, pose: pose, millis: millis) }
        if moment.act == .energy { drawEnergyDrink(moment.actMillis, pose: pose) }
        drawMoodProps(moment.act, moment.actMillis, pose: pose, millis: millis)
        if moment.act == .typing { drawKeyboard(moment.actMillis) }
    }
}

/// 마스코트 몸의 한 점(심벌 viewport 좌표)이 무대 어디에 있는지입니다.
func onBody(_ pose: MascotPose, _ at: CGPoint) -> CGPoint {
    CGPoint(x: pose.x, y: pose.y)
        + mascotPointOffset(
            at,
            rotation: pose.rotation,
            scaleX: pose.scaleX,
            scaleY: pose.scaleY,
            size: CompletingStage.mascotSize
        )
}

func rect(_ left: Double, _ top: Double, _ right: Double, _ bottom: Double) -> CGRect {
    CGRect(x: left, y: top, width: right - left, height: bottom - top)
}
