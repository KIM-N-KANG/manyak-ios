import ManyakDesignSystem
import SwiftUI

// 실시간 이미지 무대가 쓰는 그리기 도구입니다. 소품의 모양은 심벌 viewport나 그림 격자 안에서 한 번씩만 쓰는
// 연출 수치이고 웹, Android와 같은 값입니다.

/// 무대가 쓰는 테마 색입니다. 색을 섞어야 해서 그리는 순간의 라이트, 다크 값으로 풀어 둡니다. `pencil`은 연필 선처럼
/// 종이 위에서 또렷해야 하는 회색입니다.
struct StagePalette {
    let brand: Color.Resolved
    let paper: Color.Resolved
    let ink: Color.Resolved
    let pencil: Color.Resolved

    init(_ colors: ManyakColors, in environment: EnvironmentValues) {
        brand = colors.brand.resolve(in: environment)
        paper = colors.surfaceRaised.resolve(in: environment)
        ink = colors.borderStrong.resolve(in: environment)
        pencil = colors.textSubtlest.resolve(in: environment)
    }
}

extension Color.Resolved {
    /// 두 색을 sRGB 값 그대로 `ratio`만큼 섞습니다. 웹 무대와 같은 색이 나오도록 지각 색 공간을 거치지 않습니다.
    func mixed(with other: Color.Resolved, _ ratio: Double) -> Color.Resolved {
        let amount = Float(ratio)
        return Color.Resolved(
            red: red + (other.red - red) * amount,
            green: green + (other.green - green) * amount,
            blue: blue + (other.blue - blue) * amount,
            opacity: opacity + (other.opacity - opacity) * amount
        )
    }

    func withOpacity(_ value: Double) -> Color.Resolved {
        var color = self
        color.opacity = Float(value)
        return color
    }

    var shading: GraphicsContext.Shading { .color(Color(self)) }
}

extension StagePoint {
    func scaled(_ unit: Double) -> CGPoint { CGPoint(x: x * unit, y: y * unit) }

    var cgPoint: CGPoint { CGPoint(x: x, y: y) }
}

extension GraphicsContext {
    /// 무대 바탕에 옅은 점을 고르게 깝니다. 장면이 바쁘므로 바탕은 가만히 둡니다.
    func drawStageDots(_ color: Color.Resolved, gap: Double, radius: Double, size: CGSize) {
        let columns = Int(size.width / gap)
        let rows = Int(size.height / gap)
        let left = (size.width - Double(columns) * gap) / 2
        let top = (size.height - Double(rows) * gap) / 2
        var dots = Path()
        for row in 0...rows {
            for column in 0...columns {
                let center = CGPoint(x: left + Double(column) * gap, y: top + Double(row) * gap)
                dots.addEllipse(
                    in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                )
            }
        }
        fill(dots, with: color.shading)
    }

    /// 바닥에 깔리는 그림자입니다. 높이 뜰수록 작고 옅어집니다.
    func drawStageShadow(_ pose: StagePose, unit: Double, mascotSize: Double, floor: Double, color: Color.Resolved) {
        let height = StageCurve.clamp((floor - pose.y) / 0.9)
        let width = mascotSize * 0.62 * (1 - 0.5 * height) * pose.scaleX * unit
        let depth = 0.1 * mascotSize * unit
        let rect = CGRect(x: pose.x * unit - width / 2, y: floor * unit - depth / 2, width: width, height: depth)
        let shadow = color.withOpacity(Double(color.opacity) * 0.16 * (1 - 0.7 * height))
        fill(Path(ellipseIn: rect), with: shadow.shading)
    }

    /// 소품 묶음을 한 장으로 그린 뒤 투명도를 입힙니다. 겹치는 붓질과 둥근 선 끝을 각각 반투명하게 그리면 겹친 자리만
    /// 진해지므로, 소품은 불투명하게 그리고 투명도는 여기서 한 번에 줍니다.
    func withAlpha(_ alpha: Double, _ draw: (inout GraphicsContext) -> Void) {
        guard alpha > 0 else { return }
        var context = self
        guard alpha < 1 else {
            draw(&context)
            return
        }
        context.opacity *= alpha
        context.drawLayer { layer in
            layer.opacity = 1
            draw(&layer)
        }
    }

    /// 끝이 둥근 직선입니다. 자리와 굵기는 무대 폭 단위입니다.
    func stageLine(from: StagePoint, to: StagePoint, width: Double, color: Color.Resolved, unit: Double) {
        line(from: from.scaled(unit), to: to.scaled(unit), width: width * unit, color: color)
    }

    /// 끝이 둥근 직선입니다. 자리와 굵기는 지금 좌표계 그대로입니다.
    func line(from: CGPoint, to: CGPoint, width: Double, color: Color.Resolved) {
        var path = Path()
        path.move(to: from)
        path.addLine(to: to)
        stroke(path, with: color.shading, style: StrokeStyle(lineWidth: width, lineCap: .round))
    }

    /// 붓길을 `progress`만큼 긋습니다. 마디마다 굵기를 바꿔 붓이 눌렸다 들리는 결을 냅니다. 격자 좌표로 옮긴
    /// 좌표계에 그립니다.
    ///
    /// - Parameter pressure: 길이 비율에서 굵기 비율로 바꾸는 함수입니다.
    func drawStroke(
        _ brushPath: StageBrushPath,
        progress: Double,
        width: Double,
        color: Color.Resolved,
        pressure: (Double) -> Double
    ) {
        guard progress > 0 else { return }
        let points = brushPath.points
        let lengths = brushPath.lengths
        let end = min(progress, 1) * brushPath.total
        for index in points.indices.dropFirst() {
            guard lengths[index - 1] < end else { break }
            let span = lengths[index] - lengths[index - 1]
            let ratio = span > 0 ? min((end - lengths[index - 1]) / span, 1) : 1
            let from = points[index - 1]
            line(
                from: from.cgPoint,
                to: (from + (points[index] - from) * ratio).cgPoint,
                width: width * pressure((lengths[index - 1] + span * ratio * 0.5) / brushPath.total),
                color: color
            )
        }
    }
}

enum StagePressure {
    /// 연필 결입니다. 양 끝만 살짝 가늘고 중간은 고르되 손떨림처럼 조금씩 굵기가 바뀝니다.
    static func pencil(_ ratio: Double) -> Double {
        (0.55 + 0.45 * pow(max(sin(.pi * ratio), 0), 0.3)) * (0.85 + 0.15 * sin(ratio * 37))
    }

    /// 붓 결입니다. 양 끝은 가늘고 가운데가 눌려 굵습니다.
    static func brush(_ ratio: Double) -> Double {
        0.2 + 0.8 * pow(max(sin(.pi * ratio), 0), 0.6)
    }

    /// 처음부터 끝까지 같은 굵기로 칠하는 결입니다. 영역 안으로 잘라 칠하는 밑칠에 씁니다.
    static func flat(_: Double) -> Double { 1 }
}

// MARK: - 마스코트와 화가 소품

extension GraphicsContext {
    /// 로고 심벌을 움직이는 캐릭터로 그립니다. `feet`는 심벌 아래 끝의 가운데이고 `size`는 64단위 viewport 한 변의
    /// 길이입니다. 찌그러뜨림은 발을 붙잡은 채 퍼지고, 회전은 몸 가운데를 축으로 돕니다.
    func drawStageMascot(
        _ pose: StagePose,
        feet: CGPoint,
        size: Double,
        color: Color.Resolved,
        eyeOpenness: Double
    ) {
        let center = StageMascotShape.center
        let bottom = StageMascotShape.bottom
        let unit = size / StageMascotShape.viewport
        var context = self
        context.translateBy(x: feet.x - center * unit, y: feet.y - bottom * unit)
        context.translateBy(x: center * unit, y: center * unit)
        context.rotate(by: .degrees(pose.rotation))
        context.translateBy(x: -center * unit, y: -center * unit)
        context.translateBy(x: center * unit, y: bottom * unit)
        context.scaleBy(x: pose.scaleX, y: pose.scaleY)
        context.translateBy(x: -center * unit, y: -bottom * unit)
        context.scaleBy(x: unit, y: unit)

        let shading = color.shading
        context.stroke(
            StageMascotBody.path,
            with: shading,
            style: StrokeStyle(lineWidth: 7.6, lineCap: .round, lineJoin: .round)
        )
        let eyeY = 24.0
        for eyeX in [25.0, 39.0] {
            switch pose.eyes {
            case .round:
                let height = 8 * StageCurve.clamp(eyeOpenness, 0.1, 1)
                let rect = CGRect(
                    x: eyeX - 4 + pose.look.x * 2,
                    y: eyeY - height / 2 + pose.look.y * 2,
                    width: 8,
                    height: height
                )
                context.fill(Path(ellipseIn: rect), with: shading)
            case .smile:
                let bend = -7.0
                var smile = Path()
                smile.move(to: CGPoint(x: eyeX - 4.5, y: 25 - bend / 3))
                smile.addQuadCurve(
                    to: CGPoint(x: eyeX + 4.5, y: 25 - bend / 3),
                    control: CGPoint(x: eyeX, y: 25 + bend)
                )
                context.stroke(
                    smile,
                    with: shading,
                    style: StrokeStyle(lineWidth: 3.4, lineCap: .round, lineJoin: .round)
                )
            case .sparkle:
                var star = Path()
                for corner in 0..<8 {
                    let radius = corner.isMultiple(of: 2) ? 6.0 : 1.7
                    let angle = Double(corner) * .pi / 4
                    let point = CGPoint(x: eyeX + sin(angle) * radius, y: eyeY - cos(angle) * radius)
                    if corner == 0 { star.move(to: point) } else { star.addLine(to: point) }
                }
                star.closeSubpath()
                context.fill(star, with: shading)
            }
        }
    }

    /// 살짝 한쪽으로 처진 화가 베레모를 무대에서 튀지 않게 연필 회색으로 그립니다. 꼭지와 띠를 달고, 심벌 viewport
    /// 단위로 얹힐 자리를 원점으로 그립니다. 띠는 바탕 밝기의 반대쪽으로 섞어 테마마다 바탕과 갈리게 합니다.
    func drawBeret(_ palette: StagePalette) {
        let paper = palette.paper
        let shade: Color.Resolved =
            paper.red + paper.green + paper.blue > 1.5
            ? Color.Resolved(red: 0, green: 0, blue: 0) : Color.Resolved(red: 1, green: 1, blue: 1)
        let felt = palette.pencil
        var hat = Path()
        hat.move(to: CGPoint(x: -17, y: 1.5))
        hat.addCurve(
            to: CGPoint(x: 2, y: -10.5),
            control1: CGPoint(x: -19.5, y: -6),
            control2: CGPoint(x: -8, y: -10.5)
        )
        hat.addCurve(
            to: CGPoint(x: 17.5, y: 0.5),
            control1: CGPoint(x: 12, y: -10.5),
            control2: CGPoint(x: 20.5, y: -6)
        )
        hat.addCurve(to: CGPoint(x: -17, y: 1.5), control1: CGPoint(x: 15, y: 3.6), control2: CGPoint(x: -13, y: 4.6))
        hat.closeSubpath()
        fill(hat, with: felt.shading)
        var band = Path()
        band.move(to: CGPoint(x: -15.5, y: 2))
        band.addQuadCurve(to: CGPoint(x: 16, y: 1), control: CGPoint(x: 0, y: 5))
        stroke(
            band,
            with: felt.mixed(with: shade, 0.35).shading,
            style: StrokeStyle(lineWidth: 2.2, lineCap: .round)
        )
        line(from: CGPoint(x: 1, y: -10), to: CGPoint(x: 2.4, y: -14), width: 2.8, color: felt)
    }

    /// 붓입니다. 쥔 자리를 원점으로 붓털 끝이 아래(+y)로 가게 심벌 viewport 단위로 그립니다. 누르면 붓털이 넓게
    /// 퍼지고, 휘면 붓털 배가 옆으로 휩니다. 붓털 끝 자리는 누름과 휨에 상관없이 그대로라 붓털 끝으로 긋는 계산과
    /// 어긋나지 않습니다.
    ///
    /// - Parameters:
    ///   - press: 0...1 누름입니다.
    ///   - bend: -1...1 휨입니다. 양수면 붓털 배가 +x 쪽으로 휩니다.
    func drawBrush(_ palette: StagePalette, paint: Color.Resolved, press: Double, bend: Double) {
        let tip = StageMascotShape.brushTipLength
        line(
            from: CGPoint(x: 0, y: -StageMascotShape.brushHandleLength),
            to: CGPoint(x: 0, y: -2),
            width: 4,
            color: palette.pencil
        )
        line(from: CGPoint(x: 0, y: -2), to: CGPoint(x: 0, y: 4), width: 5.2, color: palette.ink)
        let half = 2.8 + 2.4 * press
        let belly = 4.4 + 3.4 * press
        let sway = 2.5 * bend
        var bristles = Path()
        bristles.move(to: CGPoint(x: -half, y: 4))
        bristles.addCurve(
            to: CGPoint(x: 0, y: tip),
            control1: CGPoint(x: -belly + sway, y: 8.5),
            control2: CGPoint(x: -2 - 1.6 * press + sway, y: 12.5)
        )
        bristles.addCurve(
            to: CGPoint(x: half, y: 4),
            control1: CGPoint(x: 2 + 1.6 * press + sway, y: 12.5),
            control2: CGPoint(x: belly + sway, y: 8.5)
        )
        bristles.closeSubpath()
        fill(bristles, with: paint.shading)
        stroke(bristles, with: palette.pencil.shading, lineWidth: 0.8)
    }
}

/// 로고 심벌과 같은 마스코트 몸 경로입니다. 좌표는 64단위 심벌 viewport입니다. 디자인 시스템의 말하는 마스코트와
/// 같은 경로이고, 그쪽은 타깃 밖으로 공개하지 않아 여기 따로 둡니다.
private enum StageMascotBody {
    /// `M30,44H24A12,12 0 0 1 12,32V20A12,12 0 0 1 24,8H40A12,12 0 0 1 52,20V44C52,51 50,56 44,56H16`
    static let path: Path = {
        var path = Path()
        path.move(to: CGPoint(x: 30, y: 44))
        path.addLine(to: CGPoint(x: 24, y: 44))
        // 각도는 y가 아래로 커지는 좌표라 양의 변화가 화면에서 시계 방향입니다.
        path.addRelativeArc(center: CGPoint(x: 24, y: 32), radius: 12, startAngle: .degrees(90), delta: .degrees(90))
        path.addLine(to: CGPoint(x: 12, y: 20))
        path.addRelativeArc(center: CGPoint(x: 24, y: 20), radius: 12, startAngle: .degrees(180), delta: .degrees(90))
        path.addLine(to: CGPoint(x: 40, y: 8))
        path.addRelativeArc(center: CGPoint(x: 40, y: 20), radius: 12, startAngle: .degrees(270), delta: .degrees(90))
        path.addLine(to: CGPoint(x: 52, y: 44))
        path.addCurve(to: CGPoint(x: 44, y: 56), control1: CGPoint(x: 52, y: 51), control2: CGPoint(x: 50, y: 56))
        path.addLine(to: CGPoint(x: 16, y: 56))
        return path
    }()
}
