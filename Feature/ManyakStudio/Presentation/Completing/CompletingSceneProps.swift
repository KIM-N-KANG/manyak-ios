import SwiftUI

// 키워드 칩, 스토리라인 카드, 원고와 키보드, 이젤과 인물화입니다. 자리와 크기는 표지 폭이나 캔버스 격자에 대한
// 비율이고 웹, Android와 같은 값입니다.

/// 머리가 카드에 닿는 순간입니다. 머리받기 점프의 한가운데입니다.
private let headbuttContact = 0.5

private let paper = rect(0.2, 0.24, 0.8, 0.84)
private let keyboard = rect(0.16, CompletingStage.floor - 0.085, 0.84, CompletingStage.floor + 0.075)
private let lineWidths = [0.62, 1, 0.9, 1, 0.55]
private let keyInset = 0.024
private let keyGap = 0.012

/// 목도리를 두르면 함께 드러나는 목과 어깨선입니다.
private let portraitBody = [
    BrushPath(svg: "M33,66 L34,76 Q22,82 16,100"),
    BrushPath(svg: "M45,76 Q58,80 70,98"),
]
private let scarfTail = BrushPath(svg: "M31,77 C25,85 19,84 13,92")

extension StagePainter {
    /// 키워드 칩 무리입니다. 차례로 튀어나와 발판이 되고, 마스코트가 밟은 칩은 그 순간 브랜드 색으로 채워지며 통 튑니다.
    func drawKeywordChips(_ actMillis: Int) {
        withAlpha(1 - StoryCompleting.cueProgress(.keywordsLeave, actMillis)) { painter in
            for (index, chip) in CompletingProps.chips.enumerated() {
                let enter = StoryCompleting.propVisibility(.keywords, actMillis, enterDelay: index * 45)
                let pickedAt = CompletingProps.picked.first { $0.index == index }.map {
                    StoryCompleting.cueStart($0.cue)
                }
                let since = pickedAt.map { actMillis - $0 } ?? -1
                let picked = since >= 0
                let pop = picked ? 1 + 0.14 * sin(.pi * clamp(Double(since) / 240)) : 1
                let chipRect = rect(chip.left, chip.top, chip.right, chip.top + CompletingProps.chipHeight)
                let center = CGPoint(x: chipRect.midX, y: chipRect.midY)
                painter.scaled(enter * pop, pivot: center * unit) { chipPainter in
                    chipPainter.card(
                        chipRect,
                        outline: picked ? palette.brand : palette.ink,
                        fill: picked ? palette.brand : palette.paper,
                        corner: CompletingProps.chipHeight / 2
                    )
                    let word = chipRect.width * 0.5
                    chipPainter.stageLine(
                        CGPoint(x: center.x - word / 2, y: center.y),
                        CGPoint(x: center.x + word / 2, y: center.y),
                        width: 0.018,
                        color: picked ? palette.paper : palette.ink
                    )
                }
            }
        }
    }

    /// 스토리라인 카드 세 장입니다. 아래에서 차례로 올라오고, 마스코트가 올려다보는 카드는 테두리가 물들며 살짝 뜹니다.
    /// 머리로 받은 카드는 위로 튕겨 고른 표시가 붙고 나머지는 흐려지며 가라앉습니다.
    func drawStorylines(_ actMillis: Int) {
        let pickAt =
            StoryCompleting.cueStart(.storylinePick)
            + Int(Double(StoryCompleting.cueMillis(.storylinePick)) * headbuttContact)
        let sincePick = actMillis - pickAt
        for (index, left) in CompletingProps.storylineLefts.enumerated() {
            let enter = StoryCompleting.propVisibility(.storyline, actMillis, enterDelay: index * 90)
            let hover: Double =
                switch index {
                case 0: sin(.pi * StoryCompleting.cueProgress(.storyline1Look, actMillis))
                case 2: sin(.pi * StoryCompleting.cueProgress(.storyline3Look, actMillis))
                default: 0
                }
            let isPicked = index == CompletingProps.pickedStoryline
            let chosen: Double = isPicked && sincePick >= 0 ? 1 : 0
            let dimmed = isPicked ? 0 : clamp(Double(sincePick) / 300)
            let bump = chosen * sin(.pi * clamp(Double(sincePick) / 260)) * 0.05
            let rise = (1 - enter) * 0.12 - hover * 0.015 - bump + dimmed * 0.03
            withAlpha(clamp(enter) * (1 - 0.65 * dimmed)) { painter in
                painter.translated(y: rise * unit) { card in
                    let width = CompletingProps.storylineWidth
                    card.storylineCard(
                        rect(left, CompletingProps.storylineTop, left + width, CompletingProps.storylineBottom),
                        highlight: max(hover, chosen)
                    )
                    if chosen > 0 {
                        let badge = easeOutBack(clamp(Double(sincePick) / 260))
                        card.checkBadge(
                            CGPoint(x: left + width - 0.02, y: CompletingProps.storylineTop + 0.02),
                            radius: 0.045 * badge
                        )
                    }
                }
            }
        }
    }

    /// 제목 줄 하나와 본문 줄 넷입니다. `highlight`만큼 테두리와 제목이 브랜드 색으로 물듭니다.
    private func storylineCard(_ cardRect: CGRect, highlight: Double) {
        card(cardRect, outline: mix(palette.ink, palette.brand, highlight))
        let inset = 0.04
        let inner = cardRect.width - inset * 2
        for (index, width) in [0.62, 1, 0.82, 1, 0.7].enumerated() {
            let title = index == 0
            let y = cardRect.minY + 0.07 + Double(index) * 0.06 + (title ? 0 : 0.02)
            stageLine(
                CGPoint(x: cardRect.minX + inset, y: y),
                CGPoint(x: cardRect.minX + inset + inner * width, y: y),
                width: title ? 0.024 : 0.014,
                color: title ? mix(palette.ink, palette.brand, highlight) : palette.ink
            )
        }
    }

    /// 고른 카드 모서리에 붙는 체크 표시입니다.
    private func checkBadge(_ center: CGPoint, radius: Double) {
        guard radius > 0 else { return }
        circle(center * unit, radius: radius * unit, palette.brand)
        var check = Path()
        check.move(to: CGPoint(x: center.x - radius * 0.42, y: center.y + radius * 0.02) * unit)
        check.addLine(to: CGPoint(x: center.x - radius * 0.1, y: center.y + radius * 0.34) * unit)
        check.addLine(to: CGPoint(x: center.x + radius * 0.45, y: center.y - radius * 0.3) * unit)
        stroke(check, palette.paper, width: radius * 0.26 * unit, round: true)
    }

    /// 원고와 키보드가 함께 나타났다가 다 쓰고 기뻐 뛰는 동안 함께 사라집니다.
    private func writingVisibility(_ actMillis: Int) -> Double {
        let enter = easeOutBack(clamp(Double(actMillis) / 320))
        let exit = clamp(Double(actMillis - StoryCompleting.cueStart(.typingDone) - 140) / 360)
        return enter * (1 - exit)
    }

    /// 키보드 위에 떠서 한 줄씩 차오르는 원고입니다.
    func drawManuscript(_ actMillis: Int) {
        let visibility = writingVisibility(actMillis)
        withAlpha(clamp(visibility)) { painter in
            painter.scaled(0.8 + 0.2 * visibility, pivot: CGPoint(x: paper.midX, y: paper.maxY) * unit) { sheet in
                sheet.card(paper)
                sheet.manuscriptLines(actMillis)
            }
        }
    }

    private func manuscriptLines(_ actMillis: Int) {
        let (stroke, progress) = StoryCompleting.keystroke(at: actMillis)
        let typingStart = StoryCompleting.cueStart(.typing)
        let typed =
            actMillis < typingStart
            ? 0
            : min((Double(stroke) + clamp((progress - 0.5) * 2)) / Double(CompletingProps.keystrokes), 1)
        let typing = (typingStart..<StoryCompleting.cueStart(.typingDone)).contains(actMillis)
        var remaining = typed * lineWidths.reduce(0, +)
        let innerLeft = paper.minX + 0.07
        let innerWidth = paper.width - 0.14
        for (index, width) in lineWidths.enumerated() {
            let shown = min(max(remaining, 0), width)
            let writingHere = typing && remaining >= 0 && remaining < width
            remaining -= width
            let title = index == 0
            let y = paper.minY + 0.1 + Double(index) * 0.1 + (title ? 0 : 0.03)
            if shown > 0 {
                stageLine(
                    CGPoint(x: innerLeft, y: y),
                    CGPoint(x: innerLeft + innerWidth * shown, y: y),
                    width: title ? 0.034 : 0.022,
                    color: title ? mix(palette.paper, palette.brand, 0.75) : palette.ink
                )
            }
            if writingHere, (actMillis / 260).isMultiple(of: 2) {
                let x = innerLeft + innerWidth * shown + 0.03
                stageLine(CGPoint(x: x, y: y - 0.03), CGPoint(x: x, y: y + 0.03), width: 0.012, color: palette.brand)
            }
        }
    }

    /// 마스코트 앞을 가리는 키보드입니다. 아래에서 밀려 올라오고 방금 누른 키가 브랜드 색으로 빛났다 꺼집니다.
    func drawKeyboard(_ actMillis: Int) {
        let visibility = writingVisibility(actMillis)
        withAlpha(clamp(visibility)) { painter in
            painter.translated(y: (1 - visibility) * 0.25 * unit) { board in
                board.card(keyboard)
                board.keys(actMillis)
            }
        }
    }

    private func keys(_ actMillis: Int) {
        let (stroke, progress) = StoryCompleting.keystroke(at: actMillis)
        let typing = (StoryCompleting.cueStart(.typing)..<StoryCompleting.cueStart(.typingDone)).contains(actMillis)
        let columns = Double(CompletingProps.keyColumns)
        let keyWidth = (keyboard.width - 2 * keyInset - (columns - 1) * keyGap) / columns
        let keyHeight = (keyboard.height - 2 * keyInset - 2 * keyGap) / 3
        for key in 0..<CompletingProps.keyCount {
            let glow: Double =
                if !typing {
                    0
                } else if key == CompletingProps.key(for: stroke) {
                    clamp((progress - 0.35) / 0.15)
                } else if stroke > 0, key == CompletingProps.key(for: stroke - 1) {
                    1 - clamp(progress / 0.4)
                } else {
                    0
                }
            let isSpace = key == CompletingProps.keyCount - 1
            let column = isSpace ? 1.5 : Double(key % CompletingProps.keyColumns)
            let row = isSpace ? 2.0 : Double(key / CompletingProps.keyColumns)
            let width = isSpace ? keyWidth * 4 + keyGap * 3 : keyWidth
            let left = keyboard.minX + keyInset + column * (keyWidth + keyGap)
            let top = keyboard.minY + keyInset + row * (keyHeight + keyGap) + glow * 0.006
            let keyRect = CGRect(x: left * unit, y: top * unit, width: width * unit, height: keyHeight * unit)
            fill(Path(roundedRect: keyRect, cornerRadius: 0.012 * unit), mix(palette.key, palette.brand, glow))
        }
    }

    /// 이젤에 세운 세로 캔버스와 그 위의 주인공 인물화입니다. 막 시작에 튀어나오고 막 끝에 사라집니다.
    func drawEasel(_ actMillis: Int) {
        let visibility = StoryCompleting.propVisibility(.painting, actMillis)
        let props = CompletingProps.self
        let floor = CompletingStage.floor
        withAlpha(clamp(visibility)) { painter in
            painter.scaled(0.8 + 0.2 * visibility, pivot: CGPoint(x: 0.5, y: floor) * unit) { easel in
                let legTop = props.canvasBottom - 0.02
                easel.stageLine(
                    CGPoint(x: 0.3, y: legTop),
                    CGPoint(x: 0.26, y: floor + 0.01),
                    width: 0.012,
                    color: palette.ink
                )
                easel.stageLine(
                    CGPoint(x: 0.7, y: legTop),
                    CGPoint(x: 0.74, y: floor + 0.01),
                    width: 0.012,
                    color: palette.ink
                )
                let cell = props.canvasWidth / props.canvasGrid * unit
                let grid = easel.transformed {
                    $0.translateBy(x: props.canvasLeft * unit, y: props.canvasTop * unit)
                    $0.scaleBy(x: cell, y: cell)
                }
                let canvasPath = Path(
                    roundedRect: CGRect(x: 0, y: 0, width: props.canvasGrid, height: props.canvasGrid * 4 / 3),
                    cornerRadius: 4
                )
                grid.fill(canvasPath, palette.paper)
                grid.stroke(canvasPath, palette.ink, width: 1.12)
                grid.drawPortrait(actMillis)
            }
        }
    }

    /// 주인공 인물화를 캔버스 격자 좌표로 그립니다. 달을 찍어 번지게 하고, 바람에 날리는 머리를 굵은 붓으로 쓸고,
    /// 옆얼굴을 가늘게 긋고 눈을 뜨게 한 뒤, 볼을 찍고 목도리를 두르고 서명합니다.
    private func drawPortrait(_ actMillis: Int) {
        let props = CompletingProps.self
        let brand = palette.brand
        let paperColor = palette.paper
        let pencil = palette.pencil
        drawMoon(actMillis)

        let scarf = StoryCompleting.cueProgress(.scarf, actMillis)
        for body in portraitBody { brushStroke(body, scarf, width: 1.4, pencil, pressure: pencilPressure) }
        brushStroke(
            props.portraitHair,
            StoryCompleting.cueProgress(.hair, actMillis),
            width: 6,
            brand,
            pressure: brushPressure
        )

        let face = StoryCompleting.cueProgress(.face, actMillis)
        brushStroke(props.portraitFace, face, width: 1.5, pencil, pressure: pencilPressure)
        let faceEnd = StoryCompleting.cueStart(.face) + StoryCompleting.cueMillis(.face)
        let open = easeOutBack(clamp(Double(actMillis - faceEnd) / 220))
        if face >= 1, open > 0 {
            // 앞을 똑바로 보는 뜬 눈과 눈썹으로 그림 속 주인공에게 또렷한 표정을 줍니다.
            var eye = Path()
            eye.move(to: CGPoint(x: 47.5, y: 43.6))
            eye.addQuadCurve(to: CGPoint(x: 54.5, y: 43.6), control: CGPoint(x: 51, y: 43.6 - 2.4 * open))
            eye.move(to: CGPoint(x: 47, y: 39.6))
            eye.addQuadCurve(to: CGPoint(x: 55, y: 39.2), control: CGPoint(x: 51, y: 39.6 - 1.8 * open))
            context.stroke(eye, with: .color(Color(pencil)), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
            circle(CGPoint(x: 52.4, y: 44.4), radius: 1.5 * open, pencil)
        }

        let blush = easeOutBack(clamp(Double(actMillis - StoryCompleting.cueStart(.blush)) / 260))
        if blush > 0 {
            let at = props.portraitBlush
            let oval = CGRect(x: at.x - 3.6 * blush, y: at.y - 2.2 * blush, width: 7.2 * blush, height: 4.4 * blush)
            fill(Path(ellipseIn: oval), mix(paperColor, brand, 0.5))
        }

        brushStroke(props.portraitScarf, scarf, width: 6, mix(paperColor, brand, 0.6), pressure: brushPressure)
        brushStroke(scarfTail, (scarf - 0.5) * 2, width: 4.5, brand, pressure: brushPressure)
        let signature = StoryCompleting.cueProgress(.signature, actMillis)
        brushStroke(props.portraitSignature, signature, width: 1.3, brand, pressure: brushPressure)
    }

    /// 달을 찍으면 물에 번지듯 퍼지고 옆에 별이 반짝입니다.
    private func drawMoon(_ actMillis: Int) {
        let moon = CompletingProps.portraitMoon
        let since = actMillis - StoryCompleting.cueStart(.moon)
        let spread = clamp(Double(since - 60) / 700)
        guard spread > 0 else { return }
        let eased = 1 - pow(1 - spread, 3)
        wobblyBlob(moon, radius: 22 * eased, faded(palette.brand, 0.13), seed: 1)
        circle(moon, radius: 12.5 * eased, mix(palette.paper, palette.brand, 0.3))
        let twinkle = easeOutBack(clamp(Double(since - 300) / 260))
        if twinkle > 0 { sparkle(CGPoint(x: 74, y: 15), radius: 3.2 * twinkle, palette.brand) }
    }

    /// 붓길을 `progress`만큼 긋습니다. 마디마다 굵기를 바꿔 붓이 눌렸다 들리는 결을 냅니다. 격자 좌표로 옮긴 캔버스에
    /// 그립니다.
    private func brushStroke(
        _ path: BrushPath,
        _ progress: Double,
        width: Double,
        _ color: Color.Resolved,
        pressure: (Double) -> Double
    ) {
        guard progress > 0, path.total > 0 else { return }
        let points = path.points
        let lengths = path.lengths
        let end = min(progress, 1) * path.total
        for index in 1..<points.count {
            if lengths[index - 1] >= end { break }
            let span = lengths[index] - lengths[index - 1]
            let amount = span > 0 ? min((end - lengths[index - 1]) / span, 1) : 1
            let from = points[index - 1]
            let to = from + (points[index] - from) * amount
            line(
                from,
                to,
                width: width * pressure((lengths[index - 1] + span * amount * 0.5) / path.total),
                color: color
            )
        }
    }

    /// 가장자리가 물에 번진 듯 울퉁불퉁한 둥근 얼룩입니다.
    private func wobblyBlob(_ center: CGPoint, radius: Double, _ color: Color.Resolved, seed: Double) {
        guard radius > 0 else { return }
        var path = Path()
        for step in 0...32 {
            let angle = Double(step) / 32 * 2 * .pi
            let wobble = 1 + 0.05 * sin(5 * angle + seed) + 0.04 * sin(3 * angle + 1)
            let point = CGPoint(x: center.x + cos(angle) * radius * wobble, y: center.y + sin(angle) * radius * wobble)
            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.closeSubpath()
        fill(path, color)
    }
}

/// 연필 결입니다. 양 끝만 살짝 가늘고 중간은 고르되 손떨림처럼 조금씩 굵기가 바뀝니다.
private func pencilPressure(_ along: Double) -> Double {
    (0.55 + 0.45 * pow(max(sin(.pi * along), 0), 0.3)) * (0.85 + 0.15 * sin(along * 37))
}

/// 붓 결입니다. 양 끝은 가늘고 가운데가 눌려 굵습니다.
private func brushPressure(_ along: Double) -> Double { 0.2 + 0.8 * pow(max(sin(.pi * along), 0), 0.6) }
