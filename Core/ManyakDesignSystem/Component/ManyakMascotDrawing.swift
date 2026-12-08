import SwiftUI

/// 마스코트 눈 모양입니다. `focus`는 힘주는 `> <`, `smile`은 웃으며 감은 `^ ^`, `sleepy`는 졸려 감긴 `‿ ‿`,
/// `sparkle`은 반짝이는 별 눈, `wink`는 왼눈만 뜨고 오른눈은 웃으며 감은 눈, `dizzy`는 빙글빙글 도는 눈입니다.
public enum MascotEyes: Equatable, Sendable {
    case round
    case focus
    case smile
    case sleepy
    case sparkle
    case wink
    case dizzy
}

/// 마스코트 한 순간의 자세입니다. `x`, `y`는 발끝(심벌 아래 끝의 가운데) 자리이고 단위는 쓰는 무대가 정합니다.
public struct MascotPose: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var scaleX: Double
    public var scaleY: Double
    /// 몸 가운데를 축으로 돈 각도(도)입니다.
    public var rotation: Double
    /// 눈이 보는 방향입니다. 각 축 -1...1이 심벌 2단위만큼 눈을 옮깁니다.
    public var look: CGPoint
    /// 0은 뜬 눈, 1은 지그시 감은 눈입니다.
    public var squint: Double
    public var eyes: MascotEyes
    /// 몸에 쥔 붓을 몸 기준으로 더 돌린 각도(도)입니다.
    public var brush: Double
    /// 붓털을 누른 정도입니다. 0은 뾰족하고 1은 넓게 퍼집니다.
    public var press: Double

    public init(
        x: Double,
        y: Double,
        scaleX: Double = 1,
        scaleY: Double = 1,
        rotation: Double = 0,
        look: CGPoint = .zero,
        squint: Double = 0,
        eyes: MascotEyes = .round,
        brush: Double = 0,
        press: Double = 0
    ) {
        self.x = x
        self.y = y
        self.scaleX = scaleX
        self.scaleY = scaleY
        self.rotation = rotation
        self.look = look
        self.squint = squint
        self.eyes = eyes
        self.brush = brush
        self.press = press
    }
}

/// 로고 심벌과 같은 경로로 움직이는 마스코트를 그립니다. 좌표는 64단위 심벌 viewport입니다.
///
/// 찌그러뜨림은 발끝을 붙잡아 바닥에 선 채로 퍼지고, 회전은 몸 가운데를 축으로 돕니다. 웹, Android와 같은 경로와 수치입니다.
public enum MascotDrawing {
    public static let viewport = 64.0
    public static let center = 32.0
    /// 심벌 선의 아래 끝(56 + 선 두께의 절반)입니다.
    public static let bottom = 59.8
    /// 심벌이 차지하는 폭과 높이(viewport 한 변에 대한 비율)입니다. 벽과 천장에 닿는 계산에 씁니다.
    public static let widthRatio = (55.8 - 8.2) / 64
    public static let heightRatio = (59.8 - 4.2) / 64
    private static let bodyStroke = 7.6
    private static let eyeY = 24.0
    private static let eyeRadius = 4.0
    private static let eyeStroke = 3.4
    private static let eyeTravel = 2.0
    private static let eyeMinOpenness = 0.1
    private static let eyeXs = [25.0, 39.0]

    /// - Parameters:
    ///   - feet: 발끝 가운데의 점 좌표입니다.
    ///   - size: 64단위 viewport 한 변의 점 길이입니다.
    ///   - eyeOpenness: 1은 뜬 눈이고 0에 가까울수록 감긴 눈입니다. 동그란 눈에만 씁니다.
    ///   - stroke: 몸 선을 시작점부터 그린 비율입니다. 0이면 몸 선이 없고 1이면 다 그린 몸입니다.
    ///   - eyeOpacity: 눈의 불투명도입니다. 0이면 눈을 그리지 않습니다.
    public static func draw(
        _ pose: MascotPose,
        in canvas: GraphicsContext,
        feet: CGPoint,
        size: CGFloat,
        color: Color,
        eyeOpenness: Double = 1,
        stroke: Double = 1,
        eyeOpacity: Double = 1
    ) {
        let unit = size / viewport
        var context = canvas
        context.translateBy(x: feet.x - center * unit, y: feet.y - bottom * unit)
        context.translateBy(x: center * unit, y: center * unit)
        context.rotate(by: .degrees(pose.rotation))
        context.translateBy(x: -center * unit, y: -center * unit)
        context.translateBy(x: center * unit, y: bottom * unit)
        context.scaleBy(x: pose.scaleX, y: pose.scaleY)
        context.translateBy(x: -center * unit, y: -bottom * unit)
        context.scaleBy(x: unit, y: unit)

        if stroke > 0 {
            context.stroke(
                stroke < 1 ? body.trimmedPath(from: 0, to: stroke) : body,
                with: .color(color),
                style: StrokeStyle(lineWidth: bodyStroke, lineCap: .round, lineJoin: .round)
            )
        }
        guard eyeOpacity > 0 else { return }
        context.opacity *= min(eyeOpacity, 1)
        for (eyeX, side) in zip(eyeXs, [-1.0, 1.0]) {
            let shape: MascotEyes =
                switch pose.eyes {
                case .wink: side < 0 ? .round : .smile
                default: pose.eyes
                }
            drawEye(shape, x: eyeX, side: side, look: pose.look, openness: eyeOpenness, color: color, in: context)
        }
    }

    // swiftlint:disable:next function_parameter_count
    private static func drawEye(
        _ shape: MascotEyes,
        x eyeX: Double,
        side: Double,
        look: CGPoint,
        openness: Double,
        color: Color,
        in context: GraphicsContext
    ) {
        let line = StrokeStyle(lineWidth: eyeStroke, lineCap: .round, lineJoin: .round)
        switch shape {
        case .round:
            let height = eyeRadius * 2 * min(max(openness, eyeMinOpenness), 1)
            let rect = CGRect(
                x: eyeX - eyeRadius + look.x * eyeTravel,
                y: eyeY - height / 2 + look.y * eyeTravel,
                width: eyeRadius * 2,
                height: height
            )
            context.fill(Path(ellipseIn: rect), with: .color(color))
        case .focus:
            var path = Path()
            path.move(to: CGPoint(x: eyeX + side * 4, y: 20))
            path.addLine(to: CGPoint(x: eyeX - side * 3, y: eyeY))
            path.addLine(to: CGPoint(x: eyeX + side * 4, y: 28))
            context.stroke(path, with: .color(color), style: line)
        case .smile, .sleepy:
            let bend = shape == .smile ? -7.0 : 5.0
            var path = Path()
            path.move(to: CGPoint(x: eyeX - 4.5, y: 25 - bend / 3))
            path.addQuadCurve(to: CGPoint(x: eyeX + 4.5, y: 25 - bend / 3), control: CGPoint(x: eyeX, y: 25 + bend))
            context.stroke(path, with: .color(color), style: line)
        case .sparkle:
            var path = Path()
            for corner in 0..<8 {
                let radius = corner.isMultiple(of: 2) ? 6.0 : 1.7
                let angle = Double(corner) * .pi / 4
                let point = CGPoint(x: eyeX + sin(angle) * radius, y: eyeY - cos(angle) * radius)
                if corner == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            path.closeSubpath()
            context.fill(path, with: .color(color))
        case .dizzy:
            var path = Path()
            path.move(to: CGPoint(x: eyeX + 0.5, y: eyeY))
            for step in 1...24 {
                let turn = Double(step) / 24
                let angle = turn * .pi * 4 * side
                let reach = 0.5 + 4.3 * turn
                path.addLine(to: CGPoint(x: eyeX + cos(angle) * reach, y: eyeY + sin(angle) * reach))
            }
            context.stroke(
                path,
                with: .color(color),
                style: StrokeStyle(lineWidth: 1.9, lineCap: .round, lineJoin: .round)
            )
        case .wink:
            break
        }
    }

    /// `M30,44H24A12,12 0 0 1 12,32V20A12,12 0 0 1 24,8H40A12,12 0 0 1 52,20V44C52,51 50,56 44,56H16`
    private static let body: Path = {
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

// MARK: - 몸에 붙인 소품

/// 마스코트가 몸에 붙여 드는 화가 소품의 자리와 모양입니다. 자리와 길이는 64단위 심벌 viewport 좌표이고 웹, Android와
/// 같은 값입니다. 소품을 언제 어떻게 움직일지는 무대마다 정합니다.
extension MascotDrawing {
    /// 베레모가 얹히는 자리와 기울기입니다.
    public static let hatAnchor = CGPoint(x: 30, y: 5.5)
    public static let hatTilt = -12.0
    /// 몸 오른쪽에 쥔 붓의 쥔 자리와 붓털이 향하는 회전(0은 바로 아래)입니다.
    public static let brushGrip = CGPoint(x: 64, y: 38)
    public static let brushTilt = -38.0
    /// 쥔 자리에서 붓털 끝과 자루 끝까지의 길이입니다.
    static let brushTipLength = 16.0
    static let brushHandleLength = 18.0

    /// 몸에 붙여 든 소품의 한 점이 발끝 가운데에서 얼마나 떨어져 있는지입니다. 그리기의 변환(발을 붙잡은 찌그러뜨림,
    /// 몸 가운데 축 회전)과 같은 순서로 계산합니다. `size`는 viewport 한 변의 길이이고 결과도 같은 단위입니다.
    static func pointOffset(
        _ at: CGPoint,
        rotation: Double,
        scaleX: Double,
        scaleY: Double,
        size: Double
    ) -> CGPoint {
        let cell = size / viewport
        let middle = (center - bottom) * cell
        let x = (at.x - center) * cell * scaleX
        let y = (at.y - bottom) * cell * scaleY - middle
        let radians = rotation * .pi / 180
        return CGPoint(x: x * cos(radians) - y * sin(radians), y: middle + x * sin(radians) + y * cos(radians))
    }

    /// 붓털 끝이 발끝 가운데에서 얼마나 떨어져 있는지입니다. 쥔 자리는 몸과 함께 찌그러지고 돌지만 붓은 찌그러지지
    /// 않고 몸 회전과 `brush`만큼 돕니다.
    public static func brushTipOffset(
        size: Double,
        rotation: Double = 0,
        scaleX: Double = 1,
        scaleY: Double = 1,
        brush: Double = 0
    ) -> CGPoint {
        let grip = pointOffset(brushGrip, rotation: rotation, scaleX: scaleX, scaleY: scaleY, size: size)
        let radians = (brushTilt + rotation + brush) * .pi / 180
        let length = brushTipLength * size / viewport
        return CGPoint(x: grip.x - sin(radians) * length, y: grip.y + cos(radians) * length)
    }

    // swiftlint:disable function_parameter_count
    /// 바닥에 깔리는 그림자입니다. 발끝이 `floor`보다 높이 뜰수록 작고 옅어집니다. 자리, `mascotSize`와 `floor`는
    /// 무대 단위이고 `unit`을 곱해 점으로 바꿉니다.
    public static func drawShadow(
        _ pose: MascotPose,
        in context: GraphicsContext,
        unit: Double,
        mascotSize: Double,
        floor: Double,
        color: Color
    ) {
        let height = min(max((floor - pose.y) / 0.9, 0), 1)
        let width = mascotSize * 0.62 * (1 - 0.5 * height) * pose.scaleX * unit
        let depth = 0.1 * mascotSize * unit
        let rect = CGRect(x: pose.x * unit - width / 2, y: floor * unit - depth / 2, width: width, height: depth)
        context.fill(Path(ellipseIn: rect), with: .color(color.opacity(0.16 * (1 - 0.7 * height))))
    }
    // swiftlint:enable function_parameter_count

    /// 살짝 한쪽으로 처진 화가 베레모입니다. 꼭지와 띠를 달고, viewport 단위로 옮긴 좌표계에 얹힐 자리를 원점으로
    /// 그립니다. 색은 무대마다 바탕과 갈리게 정합니다.
    public static func drawBeret(in context: GraphicsContext, felt: Color, band: Color) {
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
        context.fill(hat, with: .color(felt))
        var ribbon = Path()
        ribbon.move(to: CGPoint(x: -15.5, y: 2))
        ribbon.addQuadCurve(to: CGPoint(x: 16, y: 1), control: CGPoint(x: 0, y: 5))
        context.stroke(ribbon, with: .color(band), style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
        stroke(from: CGPoint(x: 1, y: -10), to: CGPoint(x: 2.4, y: -14), width: 2.8, color: felt, in: context)
    }

    /// 붓입니다. viewport 단위로 옮긴 좌표계에 쥔 자리를 원점으로 붓털 끝이 아래(+y)로 가게 그립니다. 위로 자루, 쥔
    /// 자리 아래로 쇠테, 그 아래로 물감 묻은 붓털이 뾰족하게 모입니다. 누르면 붓털이 넓게 퍼지고, 휘면 붓털 배가
    /// 옆으로 휩니다. 붓털 끝 자리는 누름과 휨에 상관없이 그대로라 붓털 끝으로 긋는 계산과 어긋나지 않습니다.
    ///
    /// - Parameters:
    ///   - handle: 자루와 붓털 테두리 색입니다.
    ///   - ferrule: 쇠테 색입니다.
    ///   - press: 0...1 누름입니다.
    ///   - bend: -1...1 휨입니다. 양수면 붓털 배가 +x 쪽으로 휩니다.
    public static func drawBrush(
        in context: GraphicsContext,
        handle: Color,
        ferrule: Color,
        paint: Color,
        press: Double = 0,
        bend: Double = 0
    ) {
        let handleTop = CGPoint(x: 0, y: -brushHandleLength)
        stroke(from: handleTop, to: CGPoint(x: 0, y: -2), width: 4, color: handle, in: context)
        stroke(from: CGPoint(x: 0, y: -2), to: CGPoint(x: 0, y: 4), width: 5.2, color: ferrule, in: context)
        let half = 2.8 + 2.4 * press
        let belly = 4.4 + 3.4 * press
        let sway = 2.5 * bend
        var bristles = Path()
        bristles.move(to: CGPoint(x: -half, y: 4))
        bristles.addCurve(
            to: CGPoint(x: 0, y: brushTipLength),
            control1: CGPoint(x: -belly + sway, y: 8.5),
            control2: CGPoint(x: -2 - 1.6 * press + sway, y: 12.5)
        )
        bristles.addCurve(
            to: CGPoint(x: half, y: 4),
            control1: CGPoint(x: 2 + 1.6 * press + sway, y: 12.5),
            control2: CGPoint(x: belly + sway, y: 8.5)
        )
        bristles.closeSubpath()
        context.fill(bristles, with: .color(paint))
        context.stroke(bristles, with: .color(handle), lineWidth: 0.8)
    }

    private static func stroke(from: CGPoint, to: CGPoint, width: Double, color: Color, in context: GraphicsContext) {
        var path = Path()
        path.move(to: from)
        path.addLine(to: to)
        context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }
}

extension MascotPose {
    /// 마스코트 몸의 한 점(심벌 viewport 좌표)이 무대 어디에 있는지입니다. `size`는 무대 단위의 마스코트 크기입니다.
    public func point(on at: CGPoint, size: Double) -> CGPoint {
        let offset = MascotDrawing.pointOffset(at, rotation: rotation, scaleX: scaleX, scaleY: scaleY, size: size)
        return CGPoint(x: x + offset.x, y: y + offset.y)
    }
}
