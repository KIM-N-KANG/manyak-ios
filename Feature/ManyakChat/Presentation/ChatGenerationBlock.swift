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
                    ManyakSkeletonBlock(shape: theme.shapes.overlay)
                        .aspectRatio(4 / 3, contentMode: .fit)
                        .manyakSkeletonPulse()
                        .padding(.top, theme.spacing.passage)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(ChatText.sceneStatus)
            } else {
                ChatShimmerText(ChatText.writing, style: theme.typography.bodyReading)
                    .accessibilityLabel(ChatText.writingStatus)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.vertical, theme.spacing.passage)
    }
}

/// 4초마다 다음 문구로 넘어가는 대기 문구입니다. 동작 줄이기에서는 첫 문구에 멈춥니다.
struct ChatCyclingPhrases: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0

    var body: some View {
        let phrases = ChatText.scenePhrases
        // 바뀌는 동안 두 문구가 같은 자리에 겹쳐 높이가 출렁이지 않게 합니다. 큰 글자에서 줄바꿈되는 문구가 있어도 아래
        // 장면 자리가 움직이지 않게 가장 긴 문구 높이를 숨긴 글자로 잡습니다.
        ZStack(alignment: .topLeading) {
            ForEach(phrases.indices, id: \.self) { index in
                Text(phrases[index]).manyakTextStyle(theme.typography.bodyReading).hidden()
            }
            ChatShimmerText(phrases[index % phrases.count], style: theme.typography.bodyReading)
                .id(index)
                // 나가는 문구는 바로 지워 두 문구가 겹쳐 보이지 않게 합니다.
                .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .identity))
        }
        .clipped()
        .task(id: reduceMotion) {
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(theme.motion.cyclingPhraseMillis))
                guard !Task.isCancelled else { return }
                withAnimation(.easeOut(duration: Double(theme.motion.elementEnterMillis) / 1000)) { index += 1 }
            }
        }
    }
}

/// 글자 위를 밝은 띠가 지나가는 대기 문구입니다. 동작 줄이기에서는 띠 없이 흐린 글자로 멈춥니다.
struct ChatShimmerText: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let text: String
    let style: ManyakTextStyle

    init(_ text: String, style: ManyakTextStyle) {
        self.text = text
        self.style = style
    }

    var body: some View {
        Text(text)
            .manyakTextStyle(style)
            .foregroundStyle(theme.colors.textSubtlest)
            .overlay {
                if !reduceMotion {
                    TimelineView(.animation) { context in
                        let phase =
                            context.date.timeIntervalSinceReferenceDate
                            .truncatingRemainder(dividingBy: 2) / 2
                        Text(text)
                            .manyakTextStyle(style)
                            .foregroundStyle(theme.colors.textSubtle)
                            .mask {
                                LinearGradient(
                                    colors: [.clear, .white, .clear],
                                    startPoint: UnitPoint(x: phase * 2 - 0.5, y: 0.5),
                                    endPoint: UnitPoint(x: phase * 2, y: 0.5)
                                )
                            }
                    }
                }
            }
    }
}
