import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 진행 블록입니다. 이어쓰기는 보낸 입력 밴드 아래에 받은 조각을 도착 순서대로 그립니다.
///
/// 첫 조각 전에는 대기 모양을 두고, 대기가 차지한 높이를 본문이 그만큼 자랄 때까지 최소 높이로 지켜 읽던 위치가 내려앉지 않게 합니다.
struct ChatGenerationBlock: View {
    @Environment(\.manyakTheme) private var theme
    @State private var waitingHeight: CGFloat = 0

    let generation: ChatGenerationView
    let onOpenImage: (URL, _ isCharacter: Bool) -> Void

    var body: some View {
        VStack(spacing: 0) {
            if let userInput = generation.userInput, !userInput.isBlank {
                ChatUserBand(text: userInput)
            }
            Group {
                if generation.pieces.isEmpty {
                    ChatWaitingPlaceholder(realtimeImage: generation.realtimeImage)
                        .onGeometryChange(for: CGFloat.self, of: \.size.height) {
                            waitingHeight = max(waitingHeight, $0)
                        }
                        .transition(.opacity)
                } else {
                    pieces
                        .transition(.opacity)
                }
            }
            .frame(minHeight: waitingHeight, alignment: .top)
            .animation(
                .easeOut(duration: Double(theme.motion.elementExitMillis) / 1000),
                value: generation.pieces.isEmpty
            )
        }
    }

    private var pieces: some View {
        VStack(alignment: .leading, spacing: theme.spacing.passage) {
            ForEach(Array(generation.pieces.enumerated()), id: \.offset) { index, piece in
                switch piece {
                case .text(let text):
                    ManyakEmphasizedText(text, style: theme.typography.bodyReading)
                        .foregroundStyle(theme.colors.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                case .image(let name, let url):
                    ManyakCharacterImage(name: name, imageURL: url) { onOpenImage($0, true) }
                        .padding(.top, index == 0 ? 0 : theme.spacing.passage)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.vertical, theme.spacing.passage)
    }
}

/// 첫 조각 전의 대기 모양입니다. 실시간 이미지를 끄면 "다음 내용 준비 중" 반짝임, 켜면 순환 문구와 4:3 장면 자리입니다.
struct ChatWaitingPlaceholder: View {
    @Environment(\.manyakTheme) private var theme

    let realtimeImage: Bool

    var body: some View {
        Group {
            if realtimeImage {
                VStack(alignment: .leading, spacing: theme.spacing.passage) {
                    ChatCyclingPhrases()
                    theme.colors.backgroundNeutral
                        .opacity(0.6)
                        .aspectRatio(4 / 3, contentMode: .fit)
                        .clipShape(theme.shapes.overlay)
                        .manyakSkeletonPulse()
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
    static let interval = Duration.seconds(4)

    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var index = 0

    var body: some View {
        let phrases = ChatText.scenePhrases
        // 바뀌는 동안 두 문구가 같은 자리에 겹쳐 높이가 출렁이지 않게 합니다.
        ZStack(alignment: .leading) {
            ChatShimmerText(phrases[index % phrases.count], style: theme.typography.bodyMedium)
                .id(index)
                .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
        }
        .clipped()
        .task(id: reduceMotion) {
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.interval)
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
