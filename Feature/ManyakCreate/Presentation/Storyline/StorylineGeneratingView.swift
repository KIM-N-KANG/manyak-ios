import ManyakDesignSystem
import SwiftUI

/// 스토리라인을 만드는 동안의 화면입니다. 순환 문구와 15초, 30초 지연 힌트를 보입니다.
struct StorylineGeneratingView: View {
    @Environment(\.manyakTheme) private var theme

    let delayHints: Int

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: theme.spacing.compact) {
                    Text(CreateText.text("create_storyline_loading_title"))
                        .manyakTextStyle(theme.typography.titleLarge)
                        .foregroundStyle(theme.colors.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(CreateText.text("create_storyline_loading_description"))
                        .manyakTextStyle(theme.typography.bodyLarge)
                        .foregroundStyle(theme.colors.textSubtle)
                }
                CyclingPhrases(phrases: CreateText.array("create_storyline_loading_phrases", count: 3))
                    .padding(.top, theme.spacing.block)
                ForEach(0..<min(delayHints, Self.hints.count), id: \.self) { index in
                    DelayHint(seconds: Self.hints[index].seconds, text: CreateText.text(key: Self.hints[index].key))
                        .padding(.top, theme.spacing.gutter)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(theme.spacing.gutter)
        }
    }

    private static let hints = [
        (seconds: 15, key: "create_storyline_loading_hint_delayed"),
        (seconds: 30, key: "create_storyline_loading_hint_long"),
    ]
}

/// 4초마다 바뀌는 진행 문구입니다. 글자마다 25ms씩 늦게 떠오르고 문구 위로 시머가 지나갑니다.
/// 이전 문구와 다음 문구를 겹쳐 그려 글자 폭 차이로 흔들리지 않습니다. 동작 줄이기에서는 문구만 바꿔 흐리게 넘깁니다.
private struct CyclingPhrases: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var index = 0

    let phrases: [String]

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: theme.spacing.compact) {
            LoadingDots(isAnimated: !reduceMotion)
            ZStack(alignment: .leading) {
                // 글자별 움직임은 한 줄에 들어갈 때만 씁니다. 접근성 글자 크기에서는 줄을 바꿔야 해서 문구째 넘깁니다.
                if reduceMotion || dynamicTypeSize.isAccessibilitySize {
                    phraseText(phrases[index])
                        .id(index)
                        .transition(.opacity)
                } else {
                    phraseLetters(phrases[index], generation: index)
                }
            }
            .modifier(Shimmer(isActive: !reduceMotion, cycle: theme.motion.shimmerCycleMillis))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(CreateText.text("create_storyline_loading_label"))
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(theme.motion.cyclingPhraseMillis))
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: Double(theme.motion.listItemEnterMillis) / 1000)) {
                    index = (index + 1) % max(phrases.count, 1)
                }
            }
        }
    }

    private func phraseText(_ phrase: String) -> some View {
        Text(phrase)
            .manyakTextStyle(theme.typography.bodyLarge)
            .foregroundStyle(theme.colors.textSubtle)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func phraseLetters(_ phrase: String, generation: Int) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(phrase.enumerated()), id: \.offset) { offset, letter in
                Text(String(letter))
                    .manyakTextStyle(theme.typography.bodyLarge)
                    .foregroundStyle(theme.colors.textSubtle)
                    .transition(
                        .asymmetric(
                            insertion: .offset(y: theme.sizes.phraseRise).combined(with: .opacity),
                            removal: .offset(y: -theme.sizes.phraseRise).combined(with: .opacity)
                        )
                        .animation(
                            .easeOut(duration: Double(theme.motion.listItemEnterMillis) / 1000)
                                .delay(Double(offset * theme.motion.phraseLetterStaggerMillis) / 1000)
                        )
                    )
            }
        }
        .fixedSize()
        .id(generation)
    }
}

/// 앞의 점 세 개입니다. 1초 주기로 160ms씩 늦게 떠올랐다 내려옵니다.
private struct LoadingDots: View {
    @Environment(\.manyakTheme) private var theme
    let isAnimated: Bool

    var body: some View {
        TimelineView(.animation(paused: !isAnimated)) { context in
            let seconds = context.date.timeIntervalSinceReferenceDate
            HStack(spacing: theme.spacing.inline) {
                ForEach(0..<3, id: \.self) { dot in
                    Circle()
                        .fill(theme.colors.textSubtle)
                        .frame(width: theme.sizes.phraseDot, height: theme.sizes.phraseDot)
                        .offset(
                            y: isAnimated ? lift(seconds - Double(dot * theme.motion.phraseDotDelayMillis) / 1000) : 0
                        )
                }
            }
        }
        .accessibilityHidden(true)
    }

    /// 한 주기의 앞 절반 동안 위로 떠올랐다 내려옵니다.
    private func lift(_ seconds: Double) -> CGFloat {
        let cycle = Double(theme.motion.phraseDotCycleMillis) / 1000
        let phase = seconds.truncatingRemainder(dividingBy: cycle) / cycle
        guard phase >= 0, phase < 0.5 else { return 0 }
        return -theme.sizes.phraseDotLift * CGFloat(sin(phase * 2 * .pi))
    }
}

/// 글자 위로 밝은 띠가 주기마다 왼쪽에서 오른쪽으로 지나갑니다.
private struct Shimmer: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    let isActive: Bool
    let cycle: Int

    func body(content: Content) -> some View {
        if isActive {
            content.overlay {
                TimelineView(.animation) { context in
                    let progress =
                        context.date.timeIntervalSinceReferenceDate.truncatingRemainder(
                            dividingBy: Double(cycle) / 1000
                        ) / (Double(cycle) / 1000)
                    GeometryReader { proxy in
                        let band = theme.sizes.shimmerBandHalfWidth * 2
                        LinearGradient(
                            colors: [.clear, theme.colors.surface, .clear],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                        .frame(width: band)
                        .offset(x: (proxy.size.width + band) * progress - band)
                    }
                }
                .mask(content)
                .allowsHitTesting(false)
            }
        } else {
            content
        }
    }
}

/// 지연 힌트 하나입니다. "N초 지남" 구분선이 먼저 나오고 1~2초 뒤 문구가 이어집니다.
private struct DelayHint: View {
    @Environment(\.manyakTheme) private var theme
    @State private var showsText = false

    let seconds: Int
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.gutter) {
            HStack(spacing: theme.spacing.component) {
                line
                Text(CreateText.format("create_loading_hint_elapsed", seconds))
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textSubtlest)
                    .fixedSize()
                line
            }
            if showsText {
                Text(text)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textSubtlest)
                    .transition(.offset(y: theme.sizes.phraseRise).combined(with: .opacity))
            }
        }
        .transition(.opacity)
        .task {
            let motion = theme.motion
            try? await Task.sleep(
                for: .milliseconds(Int.random(in: motion.hintRevealMinMillis...motion.hintRevealMaxMillis))
            )
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: Double(motion.hintEnterMillis) / 1000)) { showsText = true }
        }
    }

    private var line: some View {
        Rectangle()
            .fill(theme.colors.border)
            .frame(height: theme.sizes.borderWidth)
            .frame(maxWidth: .infinity)
    }
}
