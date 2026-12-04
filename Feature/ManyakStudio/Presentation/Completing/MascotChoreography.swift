import Foundation
import ManyakDesignSystem

// 마스코트 안무의 재료입니다. 자세, 낱동작, 막을 이어 붙여 시간에서 자세를 계산하는 순수 함수이고 웹, Android와 같은
// 값을 씁니다. 좌표는 무대 폭을 1로 둔 값입니다.

extension CGPoint {
    static func + (lhs: CGPoint, rhs: CGPoint) -> CGPoint { CGPoint(x: lhs.x + rhs.x, y: lhs.y + rhs.y) }
    static func - (lhs: CGPoint, rhs: CGPoint) -> CGPoint { CGPoint(x: lhs.x - rhs.x, y: lhs.y - rhs.y) }
    static func += (lhs: inout CGPoint, rhs: CGPoint) { lhs = lhs + rhs }
    static func * (lhs: CGPoint, rhs: Double) -> CGPoint { CGPoint(x: lhs.x * rhs, y: lhs.y * rhs) }
    static func / (lhs: CGPoint, rhs: Double) -> CGPoint { CGPoint(x: lhs.x / rhs, y: lhs.y / rhs) }
    var length: Double { (x * x + y * y).squareRoot() }
}

func clamp(_ value: Double, _ low: Double = 0, _ high: Double = 1) -> Double { min(max(value, low), high) }

private func sign(_ value: Double) -> Double { value > 0 ? 1 : value < 0 ? -1 : 0 }

/// 0...1을 부드럽게 시작하고 멈추는 곡선으로 바꿉니다.
func smooth(_ amount: Double) -> Double {
    let clamped = clamp(amount)
    return clamped * clamped * (3 - 2 * clamped)
}

/// 살짝 넘쳤다가 자리를 잡는 등장 곡선입니다. 0 이하는 정확히 0이라 아직 나오지 않은 소품이 점으로 그려지지 않습니다.
func easeOutBack(_ amount: Double) -> Double {
    amount <= 0 ? 0 : 1 + 2.70158 * pow(amount - 1, 3) + 1.70158 * pow(amount - 1, 2)
}

/// 2.9초마다 한 번 깜빡입니다. 1은 다 뜬 눈입니다.
func blinkOpenness(_ millis: Int) -> Double {
    let phase = millis % 2900
    return phase < 2760 ? 1 : 1 - 0.9 * sin(.pi * Double(phase - 2760) / 140)
}

/// 낱동작 하나입니다. `cue`를 단 동작은 소품이 그 시작 시각과 진행도를 찾아 맞춰 움직입니다.
struct Move<Cue: Hashable & Sendable>: Sendable {
    let millis: Int
    var cue: Cue?
    let pose: @Sendable (Double) -> MascotPose

    init(_ millis: Int, cue: Cue? = nil, pose: @escaping @Sendable (Double) -> MascotPose) {
        self.millis = millis
        self.cue = cue
        self.pose = pose
    }

    func cue(_ cue: Cue) -> Move {
        Move(millis, cue: cue, pose: pose)
    }

    /// 동작 내내 `eyes` 눈 모양을 씁니다.
    func eyes(_ eyes: MascotEyes) -> Move {
        let pose = pose
        return Move(millis, cue: cue) { progress in
            var value = pose(progress)
            value.eyes = eyes
            return value
        }
    }
}

/// 제자리에서 숨 쉬듯 살짝 오르내립니다.
func stand<C: Hashable & Sendable>(_ millis: Int, _ at: CGPoint, look: CGPoint = .zero) -> Move<C> {
    Move(millis) { progress in MascotPose(x: at.x, y: at.y, scaleY: 1 + 0.015 * sin(2 * .pi * progress), look: look) }
}

/// 가만히 서서 천천히 숨 쉬며 `glances` 쪽을 차례로 둘러봅니다. 끝에는 다시 앞을 봅니다.
func idle<C: Hashable & Sendable>(
    _ millis: Int,
    _ at: CGPoint,
    glances: [CGPoint] = [CGPoint(x: -0.8, y: -0.2), CGPoint(x: 0.8, y: -0.2)]
) -> Move<C> {
    Move(millis) { progress in
        let keys = [CGPoint.zero] + glances + [CGPoint.zero]
        let position = progress * Double(keys.count - 1)
        let index = min(Int(position), keys.count - 2)
        let shift = smooth((position - Double(index) - 0.6) / 0.4)
        let breaths = max(Int((Double(millis) / 1600).rounded()), 1)
        let breath = sin(2 * .pi * progress * Double(breaths))
        return MascotPose(
            x: at.x,
            y: at.y,
            scaleX: 1 - 0.01 * breath,
            scaleY: 1 + 0.02 * breath,
            look: keys[index] + (keys[index + 1] - keys[index]) * shift
        )
    }
}

/// 작은 걸음으로 통통 튀며 천천히 걸어갑니다. 걸음마다 바닥을 누르고 공중에서는 좌우로 번갈아 기웁니다.
func stroll<C: Hashable & Sendable>(_ millis: Int, from: CGPoint, to: CGPoint, hops: Int) -> Move<C> {
    Move(millis) { progress in
        let step = progress * Double(hops)
        let index = min(Int(step), hops - 1)
        let phase = step - Double(index)
        let contact = 0.28
        let squash = phase < contact ? sin(.pi * phase / contact) : 0
        let air = phase < contact ? 0 : (phase - contact) / (1 - contact)
        let sway: Double = index.isMultiple(of: 2) ? 1 : -1
        return MascotPose(
            x: from.x + (to.x - from.x) * progress,
            y: from.y - 4 * air * (1 - air) * 0.035,
            scaleX: 1 + 0.08 * squash,
            scaleY: 1 - 0.1 * squash + 0.03 * sin(.pi * air),
            rotation: sway * 5 * sin(.pi * air),
            look: CGPoint(x: sign(to.x - from.x) * 0.7, y: 0),
            squint: 0.13 * squash
        )
    }
}

/// 기지개를 켭니다. 위로 쭉 늘어나며 눈을 지그시 감았다가 돌아옵니다.
func stretch<C: Hashable & Sendable>(_ millis: Int, _ at: CGPoint) -> Move<C> {
    Move(millis) { progress in
        let reach = pow(sin(.pi * progress), 2)
        return MascotPose(
            x: at.x,
            y: at.y,
            scaleX: 1 - 0.1 * reach,
            scaleY: 1 + 0.14 * reach,
            rotation: 5 * sin(2 * .pi * progress) * reach,
            squint: reach
        )
    }
}

/// 바닥을 누르듯 옆으로 퍼집니다. 착지와 도약 준비를 같이 맡습니다.
func crouch<C: Hashable & Sendable>(_ millis: Int, _ at: CGPoint, depth: Double = 1, look: CGPoint = .zero) -> Move<C> {
    Move(millis) { progress in
        let squash = sin(.pi * progress) * depth
        return MascotPose(
            x: at.x,
            y: at.y,
            scaleX: 1 + 0.16 * squash,
            scaleY: 1 - 0.2 * squash,
            look: look,
            squint: 0.33 * squash
        )
    }
}

/// `from`에서 `to`까지 포물선으로 납니다. 시간에 고르게 나눈 2차 베지어가 곧 포물선입니다. 빠르게 오르내릴수록 길게
/// 늘어나고 `spins` 바퀴만큼 공중제비를 돕니다.
func leap<C: Hashable & Sendable>(_ millis: Int, from: CGPoint, to: CGPoint, lift: Double, spins: Double = 0) -> Move<C>
{
    Move(millis) { progress in
        let control = CGPoint(x: (from.x + to.x) / 2, y: min(from.y, to.y) - 2 * lift)
        let position =
            from * ((1 - progress) * (1 - progress)) + control * (2 * progress * (1 - progress)) + to
            * (progress * progress)
        let velocity = (control - from) * (2 * (1 - progress)) + (to - control) * (2 * progress)
        let fastest = max(abs(control.y - from.y), abs(to.y - control.y)) * 2
        let stretch = fastest > 0 ? 0.08 * abs(velocity.y) / fastest : 0
        return MascotPose(
            x: position.x,
            y: position.y,
            scaleX: 1 - stretch * 0.6,
            scaleY: 1 + stretch,
            rotation: spins * 360 * smooth(progress),
            look: CGPoint(x: sign(to.x - from.x) * 0.8, y: sign(velocity.y) * 0.6)
        )
    }
}

/// 마스코트가 몸에 붙여 든 소품의 한 점(심벌 viewport 좌표)이 발끝 가운데에서 얼마나 떨어져 있는지입니다. 그리기의
/// 변환(발을 붙잡은 찌그러뜨림, 몸 가운데 축 회전)과 같은 순서로 계산합니다.
func mascotPointOffset(_ at: CGPoint, rotation: Double, scaleX: Double, scaleY: Double, size: Double) -> CGPoint {
    let cell = size / MascotDrawing.viewport
    let center = (MascotDrawing.center - MascotDrawing.bottom) * cell
    let x = (at.x - MascotDrawing.center) * cell * scaleX
    let y = (at.y - MascotDrawing.bottom) * cell * scaleY - center
    let radians = rotation * .pi / 180
    return CGPoint(x: x * cos(radians) - y * sin(radians), y: center + x * sin(radians) + y * cos(radians))
}

// 화가 소품입니다. 베레모가 얹히는 자리와 기울기, 몸 오른쪽에 쥔 붓의 쥔 자리와 붓털이 향하는 회전(0은 바로 아래),
// 쥔 자리에서 붓털 끝과 자루 끝까지의 길이입니다. 자리와 길이는 심벌 viewport 좌표입니다.
let hatAnchor = CGPoint(x: 30, y: 5.5)
let hatTilt = -12.0
let brushGrip = CGPoint(x: 64, y: 38)
let brushTilt = -38.0
let brushTipLength = 16.0
let brushHandleLength = 18.0

/// 붓털 끝이 발끝 가운데에서 얼마나 떨어져 있는지입니다. 쥔 자리는 몸과 함께 찌그러지고 돌지만 붓은 찌그러지지 않습니다.
func brushTipOffset(
    size: Double,
    rotation: Double = 0,
    scaleX: Double = 1,
    scaleY: Double = 1,
    brush: Double = 0
) -> CGPoint {
    let grip = mascotPointOffset(brushGrip, rotation: rotation, scaleX: scaleX, scaleY: scaleY, size: size)
    let radians = (brushTilt + rotation + brush) * .pi / 180
    let length = brushTipLength * size / MascotDrawing.viewport
    return grip + CGPoint(x: -sin(radians) * length, y: cos(radians) * length)
}

/// 격자 좌표 꺾은선과 누적 길이입니다. 곡선은 잘게 나눠 길이에 고르게 따라갈 수 있게 합니다.
struct BrushPath: Sendable {
    let points: [CGPoint]
    let lengths: [Double]
    let total: Double

    init(points: [CGPoint]) {
        self.points = points
        var lengths = [0.0]
        for index in 1..<points.count {
            lengths.append(lengths[index - 1] + (points[index] - points[index - 1]).length)
        }
        self.lengths = lengths
        total = lengths.last ?? 0
    }

    /// 붓길 길이의 `progress`만큼 간 자리입니다.
    func at(_ progress: Double) -> CGPoint {
        let target = clamp(progress) * total
        var index = 1
        while index < points.count - 1, lengths[index] < target { index += 1 }
        let span = lengths[index] - lengths[index - 1]
        let amount = span > 0 ? (target - lengths[index - 1]) / span : 0
        return points[index - 1] + (points[index] - points[index - 1]) * amount
    }

    /// `progress` 앞뒤로 붓길이 나아가는 방향의 평균입니다. 되돌아가는 자리에서는 길이가 0에 가까워집니다.
    func heading(_ progress: Double) -> CGPoint {
        let samples = 12
        let reach = 0.025
        var sum = CGPoint.zero
        var previous = at(progress - reach)
        for step in 1...samples {
            let next = at(progress - reach + 2 * reach * Double(step) / Double(samples))
            let length = (next - previous).length
            if length > 0 { sum += (next - previous) / length }
            previous = next
        }
        return sum / Double(samples)
    }

    /// SVG path 문자열(M, L, Q, C 절대 좌표)을 꺾은선으로 바꿉니다. 웹과 같은 붓길 문자열을 그대로 씁니다.
    init(svg: String) {
        let steps = 14
        var tokens: [String] = []
        var current = ""
        for character in svg {
            if "MLQC".contains(character) {
                if !current.isEmpty { tokens.append(current) }
                tokens.append(String(character))
                current = ""
            } else if character == "," || character == " " {
                if !current.isEmpty { tokens.append(current) }
                current = ""
            } else if character == "-", !current.isEmpty {
                tokens.append(current)
                current = "-"
            } else {
                current.append(character)
            }
        }
        if !current.isEmpty { tokens.append(current) }

        var points: [CGPoint] = []
        var index = 0
        var command = ""
        func read() -> Double {
            defer { index += 1 }
            return Double(tokens[index]) ?? 0
        }
        func readPoint() -> CGPoint { CGPoint(x: read(), y: read()) }
        while index < tokens.count {
            if let first = tokens[index].first, first.isLetter {
                command = tokens[index]
                index += 1
            }
            let from = points.last ?? .zero
            switch command {
            case "Q":
                let control = readPoint()
                let end = readPoint()
                for step in 1...steps {
                    let amount = Double(step) / Double(steps)
                    let rest = 1 - amount
                    points.append(from * (rest * rest) + control * (2 * amount * rest) + end * (amount * amount))
                }
            case "C":
                let control1 = readPoint()
                let control2 = readPoint()
                let end = readPoint()
                for step in 1...steps {
                    let amount = Double(step) / Double(steps)
                    let rest = 1 - amount
                    points.append(
                        from * (rest * rest * rest) + control1 * (3 * rest * rest * amount) + control2
                            * (3 * rest * amount * amount)
                            + end * (amount * amount * amount)
                    )
                }
            default:
                points.append(readPoint())
            }
        }
        self.init(points: points)
    }
}

/// 붓털 끝으로 붓길을 따라 긋습니다. 붓털 끝을 붓길에 붙잡은 채 나아가는 쪽으로 몸을 기울이되 양 끝에서는 바로 서고,
/// 눈은 붓끝을 봅니다.
func paintAlong<C: Hashable & Sendable>(
    _ millis: Int,
    stroke: BrushPath,
    toStage: @escaping @Sendable (CGPoint) -> CGPoint,
    size: Double
) -> Move<C> {
    Move(millis) { progress in
        let direction = stroke.heading(progress)
        let envelope = min(1, progress / 0.08, (1 - progress) / 0.08)
        let rotation = 12 * direction.x * envelope
        let target = toStage(stroke.at(progress))
        let offset = brushTipOffset(size: size, rotation: rotation)
        return MascotPose(
            x: target.x - offset.x,
            y: target.y - offset.y,
            rotation: rotation,
            look: CGPoint(x: 0.7, y: 0.6)
        )
    }
}

/// 안무 한 막입니다. `kind`는 그리는 쪽이 막에 맞는 소품을 고를 때 씁니다.
struct Act<Kind: Equatable & Sendable, Cue: Hashable & Sendable>: Sendable {
    let kind: Kind
    let moves: [Move<Cue>]
    var millis: Int { moves.reduce(0) { $0 + $1.millis } }
}

struct MascotMoment<Kind: Sendable>: Sendable {
    let act: Kind
    let actMillis: Int
    let pose: MascotPose
}

/// 막을 차례로 이어 한 바퀴 안무를 만듭니다. 시각으로 막과 자세를 찾고, 소품이 동작에 맞춰 바뀌는 cue의 시작과 길이를
/// 막 안의 시각으로 알려 줍니다. cue는 안무 안에서 한 번만 씁니다.
struct Choreography<Kind: Equatable & Sendable, Cue: Hashable & Sendable>: Sendable {
    let acts: [Act<Kind, Cue>]
    let loopMillis: Int
    private let cueSpans: [Cue: (start: Int, millis: Int)]

    init(_ acts: [Act<Kind, Cue>]) {
        self.acts = acts
        loopMillis = acts.reduce(0) { $0 + $1.millis }
        var spans: [Cue: (start: Int, millis: Int)] = [:]
        for act in acts {
            var start = 0
            for move in act.moves {
                if let cue = move.cue { spans[cue] = (start, move.millis) }
                start += move.millis
            }
        }
        cueSpans = spans
    }

    /// 한 바퀴 안의 시각에 마스코트가 어느 막에서 어떤 자세인지입니다.
    func moment(at timeMillis: Int) -> MascotMoment<Kind> {
        let time = ((timeMillis % loopMillis) + loopMillis) % loopMillis
        var actStart = 0
        for act in acts {
            if time < actStart + act.millis {
                let inAct = time - actStart
                var moveStart = 0
                for move in act.moves {
                    if inAct < moveStart + move.millis {
                        let progress = Double(inAct - moveStart) / Double(move.millis)
                        return MascotMoment(act: act.kind, actMillis: inAct, pose: move.pose(progress))
                    }
                    moveStart += move.millis
                }
            }
            actStart += act.millis
        }
        let last = acts[acts.count - 1]
        return MascotMoment(act: last.kind, actMillis: last.millis, pose: last.moves[last.moves.count - 1].pose(1))
    }

    /// `kind` 막(같은 막이 여럿이면 첫 막)의 길이입니다.
    func actMillis(_ kind: Kind) -> Int { acts.first { $0.kind == kind }?.millis ?? 0 }

    func cueStart(_ cue: Cue) -> Int { cueSpans[cue]?.start ?? 0 }

    func cueMillis(_ cue: Cue) -> Int { cueSpans[cue]?.millis ?? 1 }

    /// `cue` 동작이 `actMillis`에 얼마나 진행했는지(0...1)입니다.
    func cueProgress(_ cue: Cue, actMillis: Int) -> Double {
        clamp(Double(actMillis - cueStart(cue)) / Double(cueMillis(cue)))
    }
}
