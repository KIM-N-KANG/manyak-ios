import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 진행 블록입니다. 이어쓰기는 보낸 입력 밴드 아래에 받은 조각을 확정 본문과 같은 모양으로 도착 순서대로 그립니다.
///
/// 첫 조각 전에는 대기 모양을 두고, 대기가 차지한 높이를 본문이 그만큼 자랄 때까지 최소 높이로 지켜 읽던 위치가 내려앉지 않게 합니다.
struct ChatGenerationBlock: View {
    @Environment(\.manyakTheme) private var theme
    @State private var waitingHeight: CGFloat = 0

    let generation: ChatGenerationView
    let onOpenImage: (URL, _ isCharacter: Bool) -> Void

    var body: some View {
        let segments = generation.segments
        VStack(spacing: 0) {
            if let userInput = generation.userInput, !userInput.isBlank {
                ChatUserBand(text: userInput)
            }
            Group {
                if segments.isEmpty {
                    ChatWaitingPlaceholder(realtimeImage: generation.realtimeImage)
                        .onGeometryChange(for: CGFloat.self, of: \.size.height) {
                            waitingHeight = max(waitingHeight, $0)
                        }
                        .transition(.opacity)
                } else {
                    ChatAIOutput(segments: segments, endingName: nil, onOpenImage: onOpenImage)
                        .transition(.opacity)
                }
            }
            .frame(minHeight: waitingHeight, alignment: .top)
            .animation(
                .easeOut(duration: Double(theme.motion.elementExitMillis) / 1000),
                value: segments.isEmpty
            )
        }
    }
}

/// 첫 조각 전의 대기 모양입니다. 실시간 이미지를 끄면 "다음 내용 준비 중" 반짝임, 켜면 순환 문구와 그 아래 4:3 장면 자리입니다.
struct ChatWaitingPlaceholder: View {
    @Environment(\.manyakTheme) private var theme

    let realtimeImage: Bool

    var body: some View {
        Group {
            if realtimeImage {
                // 순환 문구는 본문 한 줄, 장면 자리는 그 뒤 이미지 조각과 같은 글자, 간격으로 둡니다. 글자로 시작하는 응답의
                // 첫 줄이 문구 자리에 그대로 들어오고, 끝난 응답의 글자와 이미지 사이 간격이 대기 때와 같습니다.
                VStack(alignment: .leading, spacing: theme.spacing.passage) {
                    ChatCyclingPhrases()
                    ChatRealtimeImageStage()
                        .aspectRatio(4 / 3, contentMode: .fit)
                        .padding(.top, theme.spacing.passage)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(ChatText.sceneStatus)
            } else {
                ChatWritingShimmer()
                    .accessibilityLabel(ChatText.writingStatus)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.vertical, theme.spacing.passage)
    }
}

/// 4초마다 다음 문구로 넘어가는 대기 문구입니다. Android와 같이 앞에서 점 세 개가 뛰고, 문구가 바뀔 때 나가는 글자는 위로
/// 빠지고 들어오는 글자는 아래에서 차례로 떠오르며, 문구 위로 밝은 띠가 지나갑니다. 동작 줄이기에서는 첫 문구에 멈춥니다.
struct ChatCyclingPhrases: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0
    /// 마지막으로 문구가 바뀐 때입니다. 처음 문구는 움직임 없이 바로 보입니다.
    @State private var changedAt: Date?

    var body: some View {
        let phrases = ChatText.scenePhrases
        let motion = theme.motion
        HStack(spacing: theme.spacing.compact) {
            ChatLoadingDots()
            // 나가는 문구와 들어오는 문구가 같은 자리에서 엇갈립니다. 큰 글자에서 줄바꿈되는 문구가 있어도 아래 장면 자리가
            // 움직이지 않게 가장 긴 문구 높이를 숨긴 글자로 잡습니다.
            ZStack(alignment: .topLeading) {
                ForEach(phrases.indices, id: \.self) { index in
                    Text(phrases[index]).manyakTextStyle(theme.typography.bodyReading).hidden()
                }
                // 글자마다 시간을 직접 셉니다. 사라지는 뷰의 전환은 글자 렌더러 값을 끝까지 이어 주지 않아(iOS 26 시뮬레이터
                // 녹화에서 나가는 문구가 그대로 남았다가 한 번에 사라짐) 두 문구를 시간으로 그립니다.
                TimelineView(.animation(paused: changedAt == nil)) { timeline in
                    let elapsed = changedAt.map { timeline.date.timeIntervalSince($0) * 1000 } ?? .infinity
                    ZStack(alignment: .topLeading) {
                        if index > 0 {
                            Text(phrases[(index - 1) % phrases.count])
                                .manyakTextStyle(theme.typography.bodyReading)
                                .textRenderer(ChatLetterCascade(elapsedMillis: elapsed, isExit: true, motion: motion))
                        }
                        Text(phrases[index % phrases.count])
                            .manyakTextStyle(theme.typography.bodyReading)
                            .textRenderer(ChatLetterCascade(elapsedMillis: elapsed, isExit: false, motion: motion))
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(
                ChatTextShimmer(
                    base: theme.colors.textSubtle,
                    highlight: theme.colors.text,
                    cycleMillis: motion.shimmerCycleMillis
                )
            )
        }
        .task(id: reduceMotion) {
            guard !reduceMotion else {
                index = 0
                changedAt = nil
                return
            }
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(motion.cyclingPhraseMillis))
                guard !Task.isCancelled else { return }
                index += 1
                changedAt = .now
            }
        }
    }
}

/// 문구가 바뀐 뒤 `elapsedMillis`에 글자(글리프)마다 시작을 늦춰 그립니다. Android 대기 문구와 같은 수치입니다. 들어오는 글자는
/// 한 줄 아래에서 떠오르며 나타나고, 나가는 글자는 한 줄 위로 빠지며 사라집니다. 나가는 글자 사이 간격은 들어올 때의 0.45배이고,
/// 글자 하나의 움직임은 Android 기본 곡선(FastOutSlowIn)을 따릅니다.
private struct ChatLetterCascade: TextRenderer {
    let elapsedMillis: Double
    let isExit: Bool
    let motion: ManyakMotion

    private static let curve = UnitCurve.bezier(
        startControlPoint: UnitPoint(x: 0.4, y: 0),
        endControlPoint: UnitPoint(x: 0.2, y: 1)
    )

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        let letterMillis = Double(isExit ? motion.elementExitMillis : motion.elementEnterMillis)
        let staggerMillis = Double(motion.phraseLetterStaggerMillis) * (isExit ? 0.45 : 1)
        var index = 0
        for line in layout {
            for run in line {
                for slice in run {
                    let local = min(max((elapsedMillis - Double(index) * staggerMillis) / letterMillis, 0), 1)
                    let eased = Self.curve.value(at: local)
                    let height = slice.typographicBounds.rect.height
                    var glyph = context
                    glyph.opacity = isExit ? 1 - eased : eased
                    glyph.translateBy(x: 0, y: isExit ? -eased * height : (1 - eased) * height)
                    glyph.draw(slice)
                    index += 1
                }
            }
        }
    }
}

/// 문구 앞의 점 세 개입니다. 점마다 늦게 떠올랐다 내려오며 떠오를수록 진해집니다. 동작 줄이기에서는 멈춥니다.
///
/// 점 크기와 떠오르는 높이는 Android 채팅 대기와 같이 칸 높이의 비율(반지름 1/10, 높이 3/10)이고 곡선도 Android 값입니다.
/// 제작 대기의 점(`phraseDot`)과는 Android에서도 다른 컴포넌트입니다.
private struct ChatLoadingDots: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let curve = UnitCurve.bezier(
        startControlPoint: UnitPoint(x: 0.77, y: 0),
        endControlPoint: UnitPoint(x: 0.175, y: 1)
    )

    var body: some View {
        let color = theme.colors.textSubtle
        let motion = theme.motion
        TimelineView(.animation(paused: reduceMotion)) { timeline in
            let millis = timeline.date.timeIntervalSinceReferenceDate * 1000
            Canvas { context, size in
                let column = size.width / 3
                for dot in 0..<3 {
                    let lift =
                        reduceMotion
                        ? 0
                        : lift(
                            at: millis - Double(dot * motion.phraseDotDelayMillis),
                            cycle: motion.phraseDotCycleMillis
                        )
                    let radius = size.height / 10
                    let center = CGPoint(x: column * (Double(dot) + 0.5), y: size.height * (0.5 - lift * 0.3))
                    context.fill(
                        Path(
                            ellipseIn: CGRect(
                                x: center.x - radius,
                                y: center.y - radius,
                                width: radius * 2,
                                height: radius * 2
                            )
                        ),
                        with: .color(color.opacity(0.5 + lift * 0.5))
                    )
                }
            }
        }
        .frame(width: theme.sizes.iconSmall, height: theme.sizes.iconSmall)
        .accessibilityHidden(true)
    }

    /// 한 주기의 앞 절반에 떠오르고 뒤 절반에 같은 곡선을 거꾸로 밟아 내려옵니다.
    private func lift(at millis: Double, cycle: Int) -> Double {
        let half = Double(cycle) / 2
        let phase =
            (millis.truncatingRemainder(dividingBy: Double(cycle)) + Double(cycle))
            .truncatingRemainder(dividingBy: Double(cycle)) / half
        return Self.curve.value(at: phase <= 1 ? phase : 2 - phase)
    }
}

/// 실시간 이미지를 끈 턴의 "다음 내용 준비 중"입니다. Android와 같이 가장 흐린 글자 위로 2초마다 띠가 지나가고, 띠는 다크에서
/// 본문 색, 라이트에서 글자 색을 더 옅게 한 색입니다.
struct ChatWritingShimmer: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let base = theme.colors.textSubtlest
        Text(ChatText.writing)
            .manyakTextStyle(theme.typography.bodyReading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .modifier(
                ChatTextShimmer(
                    base: base,
                    highlight: colorScheme == .dark ? theme.colors.text : base.opacity(0.2),
                    cycleMillis: theme.motion.writingShimmerMillis
                )
            )
            .accessibilityElement(children: .ignore)
    }
}

/// 글자를 `base` 색으로 칠하고 그 위로 20도 기운 `highlight` 띠가 받은 폭 밖에서 반대쪽 밖까지 한 주기에 한 번 지나갑니다.
/// 띠 그라디언트를 글자 모양으로 오려 내 띠 색의 투명도도 글자에 그대로 남습니다. 글자가 바뀔 때 한 줄 위아래로 벗어나도
/// 오려 내도록 위아래로 넉넉히 그립니다. 동작 줄이기에서는 띠 없이 `base` 색으로 멈춥니다.
private struct ChatTextShimmer: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let base: Color
    let highlight: Color
    let cycleMillis: Int

    /// tan(20°)
    private static let tilt = 0.364

    func body(content: Content) -> some View {
        if reduceMotion {
            content.foregroundStyle(base)
        } else {
            let bleed = theme.spacing.section
            content
                .hidden()
                .overlay {
                    TimelineView(.animation) { timeline in
                        let cycle = Double(cycleMillis) / 1000
                        let progress =
                            timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: cycle) / cycle
                        GeometryReader { proxy in
                            band(progress: progress, size: proxy.size)
                        }
                    }
                    .padding(.vertical, -bleed)
                    .mask { content.padding(.vertical, bleed) }
                    .allowsHitTesting(false)
                }
        }
    }

    private func band(progress: Double, size: CGSize) -> some View {
        let spread = theme.sizes.shimmerBandHalfWidth
        let width = max(size.width, 1)
        let height = max(size.height, 1)
        let center = -spread + (width + spread * 2) * progress
        let rise = spread * Self.tilt
        return LinearGradient(
            colors: [base, highlight, base],
            startPoint: UnitPoint(x: (center - spread) / width, y: (height / 2 - rise) / height),
            endPoint: UnitPoint(x: (center + spread) / width, y: (height / 2 + rise) / height)
        )
    }
}
