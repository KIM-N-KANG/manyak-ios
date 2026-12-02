import SwiftUI

/// 둥근 프로필 안에서 말하듯 움직이는 마냑 마스코트입니다. 장식이라 보조 기술에 읽히지 않습니다.
///
/// 로고 심벌과 같은 몸에 눈을 따로 그려 5초 동안 두 번 말하고 쉽니다. 동작 줄이기에서는 서 있는 첫 자세로 멈춥니다.
struct ManyakTalkingMascot: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let millis = Int(context.date.timeIntervalSince(start) * 1000)
            Canvas { canvas, size in
                MascotDrawing.draw(
                    reduceMotion ? MascotPose() : MascotTalk.pose(at: millis),
                    eyeOpenness: reduceMotion ? 1 : MascotTalk.blinkOpenness(at: millis),
                    in: &canvas,
                    width: size.width,
                    color: theme.colors.brand
                )
            }
        }
        .background(theme.colors.backgroundBrandSubtle)
        .clipShape(theme.shapes.pill)
        .accessibilityHidden(true)
    }
}

/// 마스코트 한 순간의 자세입니다. 자리는 프로필 폭에 대한 비율이고 발끝(심벌 아래 끝의 가운데)을 가리킵니다.
struct MascotPose: Equatable {
    enum Eyes: Equatable {
        case round
        case smile
    }

    var x: Double = MascotTalk.home.x
    var y: Double = MascotTalk.home.y
    var scaleX: Double = 1
    var scaleY: Double = 1
    var rotationDegrees: Double = 0
    /// 눈이 보는 방향입니다. 각 축 -1...1이 심벌 2단위만큼 눈을 옮깁니다.
    var look: CGPoint = .zero
    var eyes: Eyes = .round
}

/// 말하기 안무입니다. 시간(밀리초)에서 자세를 계산하는 순수 함수이고 웹, Android와 같은 수치입니다.
enum MascotTalk {
    /// 프로필 안에서 서 있는 발끝 자리입니다.
    static let home = (x: 0.5, y: 0.86)
    /// 말할 때 몸이 뜨는 높이(프로필 폭 비율)입니다.
    static let hop = 0.035
    static let cycleMillis = 5000
    private static let blinkCycleMillis = 2900
    private static let blinkMillis = 140

    private enum Move {
        case talk(millis: Int, syllables: Double, eyes: MascotPose.Eyes)
        case stand(millis: Int)

        var millis: Int {
            switch self {
            case .talk(let millis, _, _), .stand(let millis): millis
            }
        }
    }

    private static let moves: [Move] = [
        .talk(millis: 1800, syllables: 7, eyes: .round),
        .stand(millis: 900),
        .talk(millis: 1500, syllables: 6, eyes: .smile),
        .stand(millis: 800),
    ]

    static func pose(at millis: Int) -> MascotPose {
        var elapsed = ((millis % cycleMillis) + cycleMillis) % cycleMillis
        for move in moves {
            guard elapsed >= move.millis else {
                return pose(move, progress: Double(elapsed) / Double(move.millis))
            }
            elapsed -= move.millis
        }
        return MascotPose()
    }

    private static func pose(_ move: Move, progress: Double) -> MascotPose {
        switch move {
        case .talk(_, let syllables, let eyes):
            let settle = sin(.pi * progress)
            let beat = abs(sin(.pi * progress * syllables)) * settle
            return MascotPose(
                y: home.y - hop * beat,
                scaleX: 1 - 0.03 * beat,
                scaleY: 1 + 0.04 * beat,
                rotationDegrees: 3 * sin(.pi * progress * syllables / 2) * settle,
                look: CGPoint(x: 0.2, y: 0.3),
                eyes: eyes
            )
        case .stand:
            return MascotPose(scaleY: 1 + 0.015 * sin(2 * .pi * progress))
        }
    }

    /// 눈을 뜬 정도입니다. 2.9초마다 0.14초 동안 감았다 뜹니다.
    static func blinkOpenness(at millis: Int) -> Double {
        let phase = millis % blinkCycleMillis
        let closing = blinkCycleMillis - blinkMillis
        guard phase >= closing else { return 1 }
        return 1 - 0.9 * sin(.pi * Double(phase - closing) / Double(blinkMillis))
    }
}

/// 로고 심벌과 같은 경로로 마스코트를 그립니다. 좌표는 64단위 심벌 viewport입니다.
enum MascotDrawing {
    private static let viewport = 64.0
    private static let center = 32.0
    /// 심벌 선의 아래 끝(56 + 선 두께의 절반)입니다.
    private static let bottom = 59.8
    /// 프로필 폭 대비 몸 크기입니다. 통통 튀어도 둥근 프로필 모서리에 몸이 잘리지 않습니다.
    static let sizeRatio = 0.66
    private static let bodyStroke = 7.6
    private static let eyeY = 24.0
    private static let eyeRadius = 4.0
    private static let eyeStroke = 3.4
    private static let eyeTravel = 2.0
    private static let eyeMinOpenness = 0.1
    private static let eyeXs = [25.0, 39.0]

    static func draw(
        _ pose: MascotPose,
        eyeOpenness: Double,
        in canvas: inout GraphicsContext,
        width: CGFloat,
        color: Color
    ) {
        let unit = sizeRatio * width / viewport
        var context = canvas
        context.translateBy(x: pose.x * width - center * unit, y: pose.y * width - bottom * unit)
        context.translateBy(x: center * unit, y: center * unit)
        context.rotate(by: .degrees(pose.rotationDegrees))
        context.translateBy(x: -center * unit, y: -center * unit)
        context.translateBy(x: center * unit, y: bottom * unit)
        context.scaleBy(x: pose.scaleX, y: pose.scaleY)
        context.translateBy(x: -center * unit, y: -bottom * unit)
        context.scaleBy(x: unit, y: unit)

        let line = StrokeStyle(lineWidth: bodyStroke, lineCap: .round, lineJoin: .round)
        context.stroke(body, with: .color(color), style: line)
        for eyeX in eyeXs {
            switch pose.eyes {
            case .round:
                let height = eyeRadius * 2 * min(max(eyeOpenness, eyeMinOpenness), 1)
                let rect = CGRect(
                    x: eyeX - eyeRadius + pose.look.x * eyeTravel,
                    y: eyeY - height / 2 + pose.look.y * eyeTravel,
                    width: eyeRadius * 2,
                    height: height
                )
                context.fill(Path(ellipseIn: rect), with: .color(color))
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
                    with: .color(color),
                    style: StrokeStyle(lineWidth: eyeStroke, lineCap: .round, lineJoin: .round)
                )
            }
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
