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
    /// 바탕과 밝기가 반대인 색입니다. 라이트에서 검정 쪽, 다크에서 흰색 쪽이라 섞으면 테마마다 바탕과 갈립니다.
    let shade: Color.Resolved

    init(_ colors: ManyakColors, in environment: EnvironmentValues) {
        brand = colors.brand.resolve(in: environment)
        paper = colors.surfaceRaised.resolve(in: environment)
        ink = colors.borderStrong.resolve(in: environment)
        pencil = colors.textSubtlest.resolve(in: environment)
        shade = colors.text.resolve(in: environment)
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
