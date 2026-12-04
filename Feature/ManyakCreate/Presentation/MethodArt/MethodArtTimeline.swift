import Foundation

// 제작 방식 그림의 한 바퀴를 시간(밀리초)의 순수 함수로 둡니다. Android와 웹은 대기와 CSS 전환을 차례로 흘려보내는데,
// 같은 박자를 미리 시간표로 펼쳐 두고 그 시간의 값을 읽습니다. 수치는 웹, Android와 같습니다.

/// CSS `cubic-bezier`입니다.
struct ArtCurve: Sendable {
    private let x1: Double
    private let y1: Double
    private let x2: Double
    private let y2: Double

    init(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) {
        self.x1 = x1
        self.y1 = y1
        self.x2 = x2
        self.y2 = y2
    }

    /// 들어올 때는 길게 감속하고 나갈 때는 짧게 가속하며, 누름 반응은 한 번 튀어 오릅니다.
    static let easeOut = ArtCurve(0.16, 1, 0.3, 1)
    static let easeIn = ArtCurve(0.55, 0, 0.75, 0.2)
    static let spring = ArtCurve(0.34, 1.56, 0.64, 1)
    /// 웹에서 곡선을 따로 적지 않은 전환이 쓰는 CSS 기본 곡선 `ease`와 `ease-out`입니다.
    static let cssEase = ArtCurve(0.25, 0.1, 0.25, 1)
    static let cssEaseOut = ArtCurve(0, 0, 0.58, 1)
    static let linear = ArtCurve(0, 0, 1, 1)

    func callAsFunction(_ progress: Double) -> Double {
        guard progress > 0 else { return 0 }
        guard progress < 1 else { return 1 }
        // 진행 x에 맞는 곡선 매개변수를 뉴턴법으로 찾고 그 자리의 y를 돌려줍니다.
        var guess = progress
        for _ in 0..<8 {
            let error = bezier(guess, x1, x2) - progress
            let slope = slope(guess, x1, x2)
            guard abs(error) > 1e-6, abs(slope) > 1e-6 else { break }
            guess -= error / slope
        }
        return bezier(min(max(guess, 0), 1), y1, y2)
    }

    private func bezier(_ time: Double, _ first: Double, _ second: Double) -> Double {
        let rest = 1 - time
        return 3 * rest * rest * time * first + 3 * rest * time * time * second + time * time * time
    }

    private func slope(_ time: Double, _ first: Double, _ second: Double) -> Double {
        let rest = 1 - time
        return 3 * rest * rest * first + 6 * rest * time * (second - first) + 3 * time * time * (1 - second)
    }
}

/// 값 하나의 전환 목록입니다. 새 전환은 그 순간의 값에서 출발해 앞 전환을 끊습니다. 길이 0은 바로 바꾸기입니다.
struct ArtTrack: Sendable {
    private struct Segment: Sendable {
        let start: Double
        let millis: Double
        let target: Double
        let curve: ArtCurve
    }

    private let initial: Double
    private var segments: [Segment] = []

    init(_ initial: Double) {
        self.initial = initial
    }

    mutating func go(_ target: Double, at start: Double, millis: Double, _ curve: ArtCurve) {
        segments.append(Segment(start: start, millis: millis, target: target, curve: curve))
        segments.sort { $0.start < $1.start }
    }

    mutating func snap(_ target: Double, at start: Double) {
        go(target, at: start, millis: 0, .linear)
    }

    func value(at time: Double) -> Double {
        var current: (segment: Segment, from: Double)?
        for segment in segments {
            guard segment.start <= time else { break }
            let from = current.map { evaluate($0.segment, from: $0.from, at: segment.start) } ?? initial
            current = (segment, from)
        }
        guard let current else { return initial }
        return evaluate(current.segment, from: current.from, at: time)
    }

    private func evaluate(_ segment: Segment, from: Double, at time: Double) -> Double {
        guard segment.millis > 0 else { return segment.target }
        let progress = min(max((time - segment.start) / segment.millis, 0), 1)
        return from + (segment.target - from) * segment.curve(progress)
    }
}

/// 어절이 생성되듯 차례로 번지는 박자입니다.
enum ArtWords {
    static let staggerMillis = 45.0
    static let fadeMillis = 500.0
    static let riseMillis = 600.0

    static func totalMillis(words: Int) -> Double { Double(max(words - 1, 0)) * staggerMillis + riseMillis }
}

/// 간편 제작 그림의 한 바퀴(10,820ms)입니다. 키워드 세 개를 누르고 스토리라인 단계로 넘어가 두 번째 탭을 봅니다.
struct SimpleArtTimeline: Sendable {
    enum Target: Hashable, Sendable {
        case chip(Int)
        case secondTab
    }

    /// 손가락이 어디에서 어디로 가는 중인지와 그 진행입니다.
    struct TouchState: Sendable {
        let from: Target
        let to: Target
        let progress: Double
    }

    struct TouchMove: Sendable {
        let start: Double
        let target: Target
        let millis: Double
    }

    static let phaseParts = 3
    static let touchMoveMillis = 600.0

    private(set) var touchAlpha = ArtTrack(0)
    private(set) var touchScale = ArtTrack(1)
    private(set) var chipOn: [ArtTrack]
    private(set) var chipScale: [ArtTrack]
    private(set) var secondStep = ArtTrack(0)
    private(set) var phaseAlpha = ArtTrack(1)
    /// 키워드 단계의 제목, 라벨, 칩 묶음이 빠진 정도입니다.
    private(set) var keywordGone = Array(repeating: ArtTrack(0), count: phaseParts)
    /// 스토리라인 단계의 제목, 탭, 본문이 들어온 정도와 아직 남은 오른쪽 밀림입니다.
    private(set) var storylineAlpha = Array(repeating: ArtTrack(0), count: phaseParts)
    private(set) var storylineShift = Array(repeating: ArtTrack(1), count: phaseParts)
    private(set) var tabOn: [ArtTrack]
    private(set) var tabPosition = ArtTrack(0)
    /// 본문을 쓰기 시작한 시각과 그 스토리라인입니다.
    private(set) var writes: [(start: Double, storyline: Int)] = []
    private(set) var moves: [TouchMove] = []
    private(set) var loopMillis = 0.0
    /// 동작 줄이기에서 멈추는 장면입니다. 첫 스토리라인을 다 쓴 스토리라인 단계입니다.
    private(set) var stillMillis = 0.0

    init(picks: [Int], chipCount: Int, tabCount: Int, wordCounts: [Int]) {
        chipOn = Array(repeating: ArtTrack(0), count: chipCount)
        chipScale = Array(repeating: ArtTrack(1), count: chipCount)
        tabOn = (0..<tabCount).map { ArtTrack($0 == 0 ? 1 : 0) }
        var time = pickKeywords(picks, wordCounts: wordCounts, from: 0)
        stillMillis = time - 100
        time = switchStoryline(from: time)
        loopMillis = rest(from: time)
    }

    private mutating func pickKeywords(_ picks: [Int], wordCounts: [Int], from start: Double) -> Double {
        var time = start
        if let first = picks.first { moves.append(TouchMove(start: time, target: .chip(first), millis: 0)) }
        touchAlpha.go(1, at: time, millis: 300, .easeOut)
        for chip in picks {
            time = tap(.chip(chip), pressedChip: chip, at: time)
            chipOn[chip].go(1, at: time, millis: 200, .cssEase)
        }
        time += 450
        touchAlpha.go(0, at: time, millis: 300, .easeOut)
        // 키워드 단계가 빠르게 빠진 뒤 스토리라인 단계가 들어옵니다.
        for part in 0..<Self.phaseParts {
            keywordGone[part].go(1, at: time + Double(part) * 30, millis: 280, .easeIn)
        }
        for part in 0..<Self.phaseParts - 1 {
            let delay = 120 + Double(part) * 60
            storylineAlpha[part].go(1, at: time + delay, millis: 500, .easeOut)
            storylineShift[part].go(0, at: time + delay, millis: 700, .easeOut)
        }
        // 본문은 자리 이동 없이 투명도만 짧게 바뀝니다.
        storylineShift[Self.phaseParts - 1].snap(0, at: time)
        storylineAlpha[Self.phaseParts - 1].go(1, at: time, millis: 200, .easeIn)
        secondStep.go(1, at: time, millis: 800, .easeOut)
        time += 300
        writes.append((time, 0))
        return time + 2_600
    }

    private mutating func switchStoryline(from start: Double) -> Double {
        var time = start
        moves.append(TouchMove(start: time, target: .secondTab, millis: 0))
        touchAlpha.go(1, at: time, millis: 300, .easeOut)
        time += 350
        time = tap(.secondTab, pressedChip: nil, at: time)
        for tab in tabOn.indices {
            tabOn[tab].go(tab == 1 ? 1 : 0, at: time, millis: 300, .cssEase)
        }
        tabPosition.go(1, at: time, millis: 550, .easeOut)
        let body = Self.phaseParts - 1
        storylineAlpha[body].go(0, at: time, millis: 200, .easeIn)
        time += 200
        storylineAlpha[body].go(1, at: time, millis: 200, .easeIn)
        writes.append((time, 1))
        time += 300
        touchAlpha.go(0, at: time, millis: 300, .easeOut)
        return time + 2_800
    }

    /// 손가락이 옮겨 가 누르고, 누르는 순간 칩이 눌렸다가 튀어 오릅니다. 누른 순간을 돌려줍니다.
    private mutating func tap(_ target: Target, pressedChip: Int?, at start: Double) -> Double {
        moves.append(TouchMove(start: start, target: target, millis: Self.touchMoveMillis))
        let press = start + 620
        touchScale.go(0.72, at: press, millis: 140, .cssEaseOut)
        if let pressedChip { chipScale[pressedChip].go(0.93, at: press, millis: 120, .spring) }
        let tapped = press + 130
        touchScale.go(1, at: tapped, millis: 140, .cssEaseOut)
        if let pressedChip { chipScale[pressedChip].go(1, at: tapped, millis: 500, .spring) }
        return tapped
    }

    /// 처음 상태로 조용히 되돌립니다. 쉬는 박자는 되돌린 뒤에 두어 화면을 열면 바로 시작합니다.
    private mutating func rest(from start: Double) -> Double {
        phaseAlpha.go(0, at: start, millis: 300, .easeIn)
        let reset = start + 320
        writes.append((reset, -1))
        phaseAlpha.go(1, at: reset, millis: 350, .easeOut)
        // 되돌린 상태는 한 바퀴의 첫 상태와 같으므로 시간을 한 바퀴로 접어 읽습니다.
        return reset + 500
    }

    /// 그 시각까지 쓰고 있는 스토리라인과 쓰기 시작한 뒤 흐른 시간입니다.
    func writing(at time: Double) -> (storyline: Int, elapsed: Double)? {
        guard let last = writes.last(where: { $0.start <= time }), last.storyline >= 0 else { return nil }
        return (last.storyline, time - last.start)
    }

    func touch(at time: Double) -> TouchState? {
        guard let index = moves.lastIndex(where: { $0.start <= time }) else { return nil }
        let move = moves[index]
        let from = index > 0 && move.millis > 0 ? moves[index - 1].target : move.target
        let progress = move.millis > 0 ? ArtCurve.easeOut(min((time - move.start) / move.millis, 1)) : 1
        return TouchState(from: from, to: move.target, progress: progress)
    }
}

/// 일반 제작 그림의 한 바퀴입니다. 제목과 한 줄 소개를 한 글자씩 입력하고 장르와 인물을 하나씩 띄웁니다.
struct GeneralArtTimeline: Sendable {
    struct Typing: Sendable {
        /// 글자마다 그 글자가 칸에 들어간 시각입니다.
        let charTimes: [Double]
        let end: Double
        /// 쉬는 동안 깜빡이던 커서가 사라지는 시각입니다.
        let caretEnd: Double

        func typedCount(at time: Double) -> Int { charTimes.prefix { $0 <= time }.count }

        /// 입력 중에는 커서가 멈춰 있고, 쉬는 동안만 0.5초씩 깜빡입니다.
        func caretVisible(at time: Double) -> Bool {
            guard let first = charTimes.first, time >= first, time < caretEnd else { return false }
            guard time >= end else { return true }
            return Int((time - end) / 500).isMultiple(of: 2)
        }
    }

    struct Pop: Sendable {
        var fade: [ArtTrack]
        var rise: [ArtTrack]
        var placeholder = ArtTrack(1)
    }

    /// 두 그림이 동시에 바뀌지 않도록 처음 한 번만 박자를 엇갈립니다.
    static let startDelay = 300.0

    private(set) var formAlpha = ArtTrack(1)
    private(set) var hint: [ArtTrack]
    private(set) var ring: [ArtTrack]
    private(set) var active: [Range<Double>] = []
    private(set) var typings: [Typing] = []
    private(set) var pops: [Pop]
    private(set) var loopMillis = 0.0
    private(set) var stillMillis = 0.0

    init(texts: [String], popCounts: [Int]) {
        let fieldCount = texts.count + popCounts.count
        hint = Array(repeating: ArtTrack(0), count: fieldCount)
        ring = Array(repeating: ArtTrack(0), count: fieldCount)
        pops = popCounts.map {
            Pop(fade: Array(repeating: ArtTrack(0), count: $0), rise: Array(repeating: ArtTrack(0), count: $0))
        }
        var time = 0.0
        for field in 0..<fieldCount {
            let start = time
            hint[field].go(1, at: time, millis: 300, .cssEase)
            ring[field].go(1, at: time, millis: 300, .easeOut)
            time += 280
            if field < texts.count {
                time = type(texts[field], from: time)
            } else {
                time = popIn(field - texts.count, from: time)
            }
            active.append(start..<time)
            hint[field].go(0, at: time, millis: 300, .cssEase)
            ring[field].go(0, at: time, millis: 250, .easeIn)
            time += 120
        }
        stillMillis = time + 1_000
        time += 2_800
        formAlpha.go(0, at: time, millis: 300, .easeIn)
        time += 320
        // 되돌린 상태는 한 바퀴의 첫 상태와 같으므로 시간을 한 바퀴로 접어 읽습니다.
        formAlpha.go(1, at: time, millis: 350, .easeOut)
        loopMillis = time + 700
    }

    private mutating func type(_ text: String, from start: Double) -> Double {
        var time = start
        var charTimes: [Double] = []
        for (index, character) in text.enumerated() {
            charTimes.append(time)
            time += Self.typeDelay(character, index: index)
        }
        typings.append(Typing(charTimes: charTimes, end: time, caretEnd: time + 650))
        return time + 650
    }

    private mutating func popIn(_ group: Int, from start: Double) -> Double {
        var time = start
        for item in pops[group].fade.indices {
            pops[group].fade[item].go(1, at: time, millis: 350, .easeOut)
            pops[group].rise[item].go(1, at: time, millis: 550, .spring)
            pops[group].placeholder.go(0, at: time, millis: 200, .cssEase)
            time += 180
        }
        return time + 450
    }

    /// 사람이 치는 것처럼 글자 간격을 흔들고 띄어쓰기와 쉼표에서 잠깐 멈춥니다. Android는 매번 무작위로 흔들고, 여기서는
    /// 같은 범위(0...49ms)의 정해진 수열로 흔들어 시간에서 장면을 다시 그릴 수 있게 합니다.
    static func typeDelay(_ character: Character, index: Int) -> Double {
        let jitter = Double((index * 37 + 11) % 50)
        let pause: Double =
            switch character {
            case " ": 60
            case ",": 220
            default: 0
            }
        return 45 + jitter + pause
    }
}
