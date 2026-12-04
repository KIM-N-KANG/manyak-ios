import Foundation

// 실시간 이미지 무대의 마스코트 안무 재료입니다. 자세, 낱동작, 막을 이어 붙여 시간에서 자세를 계산하는 순수
// 함수만 둡니다. 동작 곡선의 계수는 웹, Android와 같은 값입니다.

/// 무대 위의 한 점이나 방향입니다. 무대 좌표는 무대 폭을 1로 둔 값입니다.
struct StagePoint: Equatable, Sendable {
    var x: Double
    var y: Double

    static let zero = StagePoint(x: 0, y: 0)

    var length: Double { (x * x + y * y).squareRoot() }

    static func + (lhs: StagePoint, rhs: StagePoint) -> StagePoint {
        StagePoint(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
    }

    static func += (lhs: inout StagePoint, rhs: StagePoint) {
        lhs = lhs + rhs
    }

    static func - (lhs: StagePoint, rhs: StagePoint) -> StagePoint {
        StagePoint(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
    }

    static func * (lhs: StagePoint, rhs: Double) -> StagePoint {
        StagePoint(x: lhs.x * rhs, y: lhs.y * rhs)
    }

    static func / (lhs: StagePoint, rhs: Double) -> StagePoint {
        StagePoint(x: lhs.x / rhs, y: lhs.y / rhs)
    }

    static prefix func - (point: StagePoint) -> StagePoint {
        StagePoint(x: -point.x, y: -point.y)
    }
}

/// 눈 모양입니다. 웃는 눈은 `^ ^`, 반짝이는 눈은 네 갈래 별입니다.
enum StageEyes: Sendable {
    case round
    case smile
    case sparkle
}

/// 마스코트 한 프레임의 자세입니다. `x`, `y`는 발끝 가운데입니다.
struct StagePose: Equatable, Sendable {
    var x: Double
    var y: Double
    var scaleX: Double = 1
    var scaleY: Double = 1
    var rotation: Double = 0
    var look: StagePoint = .zero
    /// 0은 뜬 눈, 1은 지그시 감은 눈입니다.
    var squint: Double = 0
    var eyes: StageEyes = .round
    /// 쥔 붓을 몸 기준으로 더 돌린 각도(도)입니다.
    var brush: Double = 0
    /// 붓털을 누른 정도입니다. 0은 뾰족한 붓털, 1은 눌려 넓게 퍼진 붓털입니다.
    var press: Double = 0
}

enum StageCurve {
    /// 0...1을 부드럽게 시작하고 멈추는 곡선으로 바꿉니다.
    static func smooth(_ ratio: Double) -> Double {
        let clamped = clamp(ratio)
        return clamped * clamped * (3 - 2 * clamped)
    }

    /// 살짝 넘쳤다가 자리를 잡는 등장 곡선입니다. 0 이하는 정확히 0이라 아직 나오지 않은 소품이 점으로 그려지지 않습니다.
    static func easeOutBack(_ ratio: Double) -> Double {
        guard ratio > 0 else { return 0 }
        return 1 + 2.70158 * pow(ratio - 1, 3) + 1.70158 * pow(ratio - 1, 2)
    }

    /// 2.9초마다 한 번 깜빡입니다. 1은 다 뜬 눈입니다.
    static func blinkOpenness(_ millis: Int) -> Double {
        let phase = millis % 2900
        guard phase >= 2760 else { return 1 }
        return 1 - 0.9 * sin(.pi * Double(phase - 2760) / 140)
    }

    static func clamp(_ value: Double, _ lower: Double = 0, _ upper: Double = 1) -> Double {
        min(max(value, lower), upper)
    }

    /// 0은 0으로 두는 부호입니다.
    static func sign(_ value: Double) -> Double {
        value > 0 ? 1 : value < 0 ? -1 : 0
    }

    static func radians(_ degrees: Double) -> Double {
        degrees * .pi / 180
    }
}

/// 마스코트 심벌의 모양 값과 몸에 든 화가 소품의 자리입니다. 자리와 길이는 64단위 심벌 viewport 좌표입니다.
enum StageMascotShape {
    static let viewport = 64.0
    static let center = 32.0
    /// 심벌 선의 아래 끝(56 + 선 두께의 절반)입니다.
    static let bottom = 59.8
    static let widthRatio = (55.8 - 8.2) / 64
    static let heightRatio = (59.8 - 4.2) / 64

    static let hatAnchor = StagePoint(x: 30, y: 5.5)
    static let hatTilt = -12.0
    static let brushGrip = StagePoint(x: 64, y: 38)
    /// 붓털이 향하는 회전입니다. 0은 바로 아래입니다.
    static let brushTilt = -38.0
    static let brushTipLength = 16.0
    static let brushHandleLength = 18.0

    /// 몸에 붙여 든 소품의 한 점이 발끝 가운데에서 얼마나 떨어져 있는지입니다. 그리기의 변환(발을 붙잡은 찌그러뜨림,
    /// 몸 가운데 축 회전)과 같은 순서로 계산합니다.
    static func pointOffset(
        _ at: StagePoint,
        rotation: Double,
        scaleX: Double,
        scaleY: Double,
        size: Double
    ) -> StagePoint {
        let cell = size / viewport
        let middle = (center - bottom) * cell
        let x = (at.x - center) * cell * scaleX
        let y = (at.y - bottom) * cell * scaleY - middle
        let radians = StageCurve.radians(rotation)
        return StagePoint(
            x: x * cos(radians) - y * sin(radians),
            y: middle + x * sin(radians) + y * cos(radians)
        )
    }

    /// 붓털 끝이 발끝 가운데에서 얼마나 떨어져 있는지입니다. 쥔 자리는 몸과 함께 찌그러지고 돌지만 붓은 찌그러지지
    /// 않고 몸 회전과 `brush`만큼 돕니다.
    static func brushTipOffset(
        size: Double,
        rotation: Double = 0,
        scaleX: Double = 1,
        scaleY: Double = 1,
        brush: Double = 0
    ) -> StagePoint {
        let grip = pointOffset(brushGrip, rotation: rotation, scaleX: scaleX, scaleY: scaleY, size: size)
        let radians = StageCurve.radians(brushTilt + rotation + brush)
        let length = brushTipLength * size / viewport
        return grip + StagePoint(x: -sin(radians) * length, y: cos(radians) * length)
    }
}

extension StagePose {
    /// 마스코트 몸의 한 점(심벌 viewport 좌표)이 무대 어디에 있는지입니다.
    func onBody(_ at: StagePoint, mascotSize: Double) -> StagePoint {
        StagePoint(x: x, y: y)
            + StageMascotShape.pointOffset(at, rotation: rotation, scaleX: scaleX, scaleY: scaleY, size: mascotSize)
    }
}

/// 격자 좌표 꺾은선과 누적 길이입니다. 곡선은 잘게 나눠 길이에 고르게 따라갈 수 있게 합니다.
struct StageBrushPath: Sendable {
    let points: [StagePoint]
    let lengths: [Double]
    let total: Double

    init(points: [StagePoint]) {
        var lengths = [0.0]
        for index in points.indices.dropFirst() {
            lengths.append(lengths[index - 1] + (points[index] - points[index - 1]).length)
        }
        self.points = points
        self.lengths = lengths
        total = lengths[lengths.count - 1]
    }

    /// SVG path 문자열(M, L, Q, C 절대 좌표)을 꺾은선으로 바꿉니다. 웹과 같은 붓길 문자열을 그대로 쓰기 위해서입니다.
    init(svg: String) {
        let curveSteps = 14
        var tokens = Self.tokens(svg)[...]
        var points: [StagePoint] = []
        var command = ""
        func read() -> Double { Double(tokens.removeFirst()) ?? 0 }
        func readPoint() -> StagePoint { StagePoint(x: read(), y: read()) }
        while let token = tokens.first {
            if token.first?.isLetter == true {
                command = token
                tokens.removeFirst()
            }
            let from = points.last ?? .zero
            switch command {
            case "M", "L":
                points.append(readPoint())
            case "Q":
                let control = readPoint()
                let end = readPoint()
                for step in 1...curveSteps {
                    let ratio = Double(step) / Double(curveSteps)
                    let rest = 1 - ratio
                    points.append(from * (rest * rest) + control * (2 * ratio * rest) + end * (ratio * ratio))
                }
            case "C":
                let control1 = readPoint()
                let control2 = readPoint()
                let end = readPoint()
                for step in 1...curveSteps {
                    let ratio = Double(step) / Double(curveSteps)
                    let rest = 1 - ratio
                    points.append(
                        from * (rest * rest * rest) + control1 * (3 * rest * rest * ratio) + control2
                            * (3 * rest * ratio * ratio) + end * (ratio * ratio * ratio)
                    )
                }
            default:
                preconditionFailure("Unsupported path command: \(command)")
            }
        }
        self.init(points: points)
    }

    private static func tokens(_ svg: String) -> [String] {
        var tokens: [String] = []
        var number = ""
        func flush() {
            if !number.isEmpty { tokens.append(number) }
            number = ""
        }
        for character in svg {
            if character.isLetter {
                flush()
                tokens.append(String(character))
            } else if character == "," || character == " " {
                flush()
            } else {
                if character == "-" { flush() }
                number.append(character)
            }
        }
        flush()
        return tokens
    }

    /// 붓길 길이의 `fraction`만큼 간 자리입니다.
    func at(_ fraction: Double) -> StagePoint {
        let target = StageCurve.clamp(fraction) * total
        var index = 1
        while index < points.count - 1 && lengths[index] < target { index += 1 }
        let span = lengths[index] - lengths[index - 1]
        let ratio = span > 0 ? (target - lengths[index - 1]) / span : 0
        return points[index - 1] + (points[index] - points[index - 1]) * ratio
    }

    /// `fraction` 앞뒤로 붓길이 나아가는 방향의 평균입니다. 꺾이거나 되돌아가는 자리에서도 값이 끊기지 않도록 짧은 마디
    /// 방향을 고르게 평균 내며, 되돌아가는 자리에서는 길이가 0에 가까워집니다.
    func heading(_ fraction: Double) -> StagePoint {
        let samples = 12
        let reach = 0.025
        var sum = StagePoint.zero
        var previous = at(fraction - reach)
        for step in 1...samples {
            let next = at(fraction - reach + 2 * reach * Double(step) / Double(samples))
            let length = (next - previous).length
            if length > 0 { sum += (next - previous) / length }
            previous = next
        }
        return sum / Double(samples)
    }
}

/// 낱동작 하나입니다. `cue`를 단 동작은 소품이 그 시작 시각과 진행도를 찾아 맞춰 움직입니다.
struct StageMove: Sendable {
    let millis: Int
    var cue: ChatRealtimeImageCue?
    let pose: @Sendable (Double) -> StagePose

    init(_ millis: Int, cue: ChatRealtimeImageCue? = nil, pose: @escaping @Sendable (Double) -> StagePose) {
        self.millis = millis
        self.cue = cue
        self.pose = pose
    }

    func cue(_ cue: ChatRealtimeImageCue) -> StageMove {
        StageMove(millis, cue: cue, pose: pose)
    }

    /// 동작 내내 `eyes` 눈 모양을 씁니다.
    func eyes(_ eyes: StageEyes) -> StageMove {
        let pose = pose
        return StageMove(millis, cue: cue) { fraction in
            var next = pose(fraction)
            next.eyes = eyes
            return next
        }
    }

    /// 동작의 붓 회전만 바꿉니다.
    func turningBrush(_ brush: @escaping @Sendable (Double) -> Double) -> StageMove {
        let pose = pose
        return StageMove(millis, cue: cue) { fraction in
            var next = pose(fraction)
            next.brush = brush(fraction)
            return next
        }
    }
}

extension StageMove {
    /// 제자리에서 숨 쉬듯 살짝 오르내립니다.
    static func stand(_ millis: Int, at: StagePoint, look: StagePoint = .zero) -> StageMove {
        StageMove(millis) { fraction in
            StagePose(x: at.x, y: at.y, scaleY: 1 + 0.015 * sin(2 * .pi * fraction), look: look)
        }
    }

    /// 가만히 서서 천천히 숨 쉬며 `glances` 쪽을 차례로 둘러봅니다. 끝에는 다시 앞을 봅니다.
    static func idle(_ millis: Int, at: StagePoint, glances: [StagePoint]) -> StageMove {
        let keys = [StagePoint.zero] + glances + [StagePoint.zero]
        let breaths = max((Double(millis) / 1600).rounded(), 1)
        return StageMove(millis) { fraction in
            let position = fraction * Double(keys.count - 1)
            let index = min(Int(position), keys.count - 2)
            let shift = StageCurve.smooth((position - Double(index) - 0.6) / 0.4)
            let breath = sin(2 * .pi * fraction * breaths)
            return StagePose(
                x: at.x,
                y: at.y,
                scaleX: 1 - 0.01 * breath,
                scaleY: 1 + 0.02 * breath,
                look: keys[index] + (keys[index + 1] - keys[index]) * shift
            )
        }
    }

    /// 바닥을 누르듯 옆으로 퍼집니다. 착지와 도약 준비를 같이 맡습니다.
    static func crouch(_ millis: Int, at: StagePoint, depth: Double = 1, look: StagePoint = .zero) -> StageMove {
        StageMove(millis) { fraction in
            let squash = sin(.pi * fraction) * depth
            return StagePose(
                x: at.x,
                y: at.y,
                scaleX: 1 + 0.16 * squash,
                scaleY: 1 - 0.2 * squash,
                look: look,
                squint: 0.33 * squash
            )
        }
    }

    /// `from`에서 `to`까지 포물선으로 납니다. 시간에 고르게 나눈 2차 베지어가 곧 포물선이고, 빠르게 오르내릴수록
    /// 길게 늘어납니다.
    static func leap(_ millis: Int, from: StagePoint, to: StagePoint, lift: Double) -> StageMove {
        let control = StagePoint(x: (from.x + to.x) / 2, y: min(from.y, to.y) - 2 * lift)
        let fastest = max(abs(control.y - from.y), abs(to.y - control.y)) * 2
        return StageMove(millis) { fraction in
            let position =
                from * ((1 - fraction) * (1 - fraction)) + control * (2 * fraction * (1 - fraction)) + to
                * (fraction * fraction)
            let velocity = (control - from) * (2 * (1 - fraction)) + (to - control) * (2 * fraction)
            let stretch = fastest > 0 ? 0.08 * abs(velocity.y) / fastest : 0
            return StagePose(
                x: position.x,
                y: position.y,
                scaleX: 1 - stretch * 0.6,
                scaleY: 1 + stretch,
                look: StagePoint(x: StageCurve.sign(to.x - from.x) * 0.8, y: StageCurve.sign(velocity.y) * 0.6)
            )
        }
    }
}

/// 안무 한 막입니다. `kind`는 그리는 쪽이 막에 맞는 소품을 고를 때 씁니다.
struct StageAct: Sendable {
    let kind: ChatRealtimeImageAct
    let moves: [StageMove]

    var millis: Int { moves.reduce(0) { $0 + $1.millis } }
}

struct StageMoment: Sendable {
    let act: ChatRealtimeImageAct
    let actMillis: Int
    let pose: StagePose
}

/// 막을 차례로 이어 한 바퀴 안무를 만듭니다. 시각으로 막과 자세를 찾고, 소품이 동작에 맞춰 바뀌는 cue의 시작과
/// 길이를 막 안의 시각으로 알려 줍니다. cue는 안무 안에서 한 번만 씁니다.
struct StageChoreography: Sendable {
    private struct CueSpan: Sendable {
        let start: Int
        let millis: Int
    }

    let acts: [StageAct]
    let loopMillis: Int
    private let cueSpans: [ChatRealtimeImageCue: CueSpan]

    init(_ acts: [StageAct]) {
        var spans: [ChatRealtimeImageCue: CueSpan] = [:]
        for act in acts {
            var start = 0
            for move in act.moves {
                if let cue = move.cue { spans[cue] = CueSpan(start: start, millis: move.millis) }
                start += move.millis
            }
        }
        self.acts = acts
        loopMillis = acts.reduce(0) { $0 + $1.millis }
        cueSpans = spans
    }

    /// 한 바퀴 안의 시각에 마스코트가 어느 막에서 어떤 자세인지입니다.
    func moment(at millis: Int) -> StageMoment {
        let time = ((millis % loopMillis) + loopMillis) % loopMillis
        var actStart = 0
        for act in acts {
            let inAct = time - actStart
            actStart += act.millis
            guard time < actStart else { continue }
            var moveStart = 0
            for move in act.moves {
                if inAct < moveStart + move.millis {
                    let pose = move.pose(Double(inAct - moveStart) / Double(move.millis))
                    return StageMoment(act: act.kind, actMillis: inAct, pose: pose)
                }
                moveStart += move.millis
            }
        }
        preconditionFailure("\(time) is outside the loop")
    }

    /// `kind` 막(같은 막이 여럿이면 첫 막)이 한 바퀴 안에서 시작하는 시각입니다.
    func actStart(_ kind: ChatRealtimeImageAct) -> Int {
        acts.prefix { $0.kind != kind }.reduce(0) { $0 + $1.millis }
    }

    func has(_ cue: ChatRealtimeImageCue) -> Bool { cueSpans[cue] != nil }

    /// `cue` 동작이 막 안에서 시작하는 시각입니다.
    func cueStart(_ cue: ChatRealtimeImageCue) -> Int { cueSpans[cue]?.start ?? 0 }

    /// `cue` 동작의 길이입니다.
    func cueMillis(_ cue: ChatRealtimeImageCue) -> Int { cueSpans[cue]?.millis ?? 0 }

    /// `cue` 동작이 `actMillis`에 얼마나 진행했는지(0...1)입니다.
    func cueProgress(_ cue: ChatRealtimeImageCue, actMillis: Int) -> Double {
        guard let span = cueSpans[cue] else { return 0 }
        return StageCurve.clamp(Double(actMillis - span.start) / Double(span.millis))
    }
}
