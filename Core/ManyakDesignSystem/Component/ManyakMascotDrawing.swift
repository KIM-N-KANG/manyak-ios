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
    public static func draw(
        _ pose: MascotPose,
        in canvas: GraphicsContext,
        feet: CGPoint,
        size: CGFloat,
        color: Color,
        eyeOpenness: Double = 1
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

        context.stroke(
            body,
            with: .color(color),
            style: StrokeStyle(lineWidth: bodyStroke, lineCap: .round, lineJoin: .round)
        )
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
