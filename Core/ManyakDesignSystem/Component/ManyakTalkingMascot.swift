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
                let pose =
                    reduceMotion ? MascotPose(x: MascotTalk.home.x, y: MascotTalk.home.y) : MascotTalk.pose(at: millis)
                MascotDrawing.draw(
                    pose,
                    in: canvas,
                    feet: CGPoint(x: pose.x * size.width, y: pose.y * size.width),
                    size: MascotTalk.sizeRatio * size.width,
                    color: theme.colors.brand,
                    eyeOpenness: reduceMotion ? 1 : MascotTalk.blinkOpenness(at: millis)
                )
            }
        }
        .background(theme.colors.backgroundBrandSubtle)
        .clipShape(theme.shapes.pill)
        .accessibilityHidden(true)
    }
}

/// 말하기 안무입니다. 시간(밀리초)에서 자세를 계산하는 순수 함수이고 웹, Android와 같은 수치입니다.
enum MascotTalk {
    /// 프로필 안에서 서 있는 발끝 자리입니다.
    static let home = (x: 0.5, y: 0.86)
    /// 프로필 폭 대비 몸 크기입니다. 통통 튀어도 둥근 프로필 모서리에 몸이 잘리지 않습니다.
    static let sizeRatio = 0.66
    /// 말할 때 몸이 뜨는 높이(프로필 폭 비율)입니다.
    static let hop = 0.035
    static let cycleMillis = 5000
    private static let blinkCycleMillis = 2900
    private static let blinkMillis = 140

    private enum Move {
        case talk(millis: Int, syllables: Double, eyes: MascotEyes)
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
        return MascotPose(x: home.x, y: home.y)
    }

    private static func pose(_ move: Move, progress: Double) -> MascotPose {
        switch move {
        case .talk(_, let syllables, let eyes):
            let settle = sin(.pi * progress)
            let beat = abs(sin(.pi * progress * syllables)) * settle
            return MascotPose(
                x: home.x,
                y: home.y - hop * beat,
                scaleX: 1 - 0.03 * beat,
                scaleY: 1 + 0.04 * beat,
                rotation: 3 * sin(.pi * progress * syllables / 2) * settle,
                look: CGPoint(x: 0.2, y: 0.3),
                eyes: eyes
            )
        case .stand:
            return MascotPose(x: home.x, y: home.y, scaleY: 1 + 0.015 * sin(2 * .pi * progress))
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
