import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 대화 영역입니다. AI 생성 안내, 프롤로그, 턴 순서로 그립니다.
///
/// 턴이 있으면 마지막 메시지에서, 없으면 프롤로그에서 시작합니다.
struct ChatTranscript: View {
    @Environment(\.manyakTheme) private var theme

    let items: [ChatTranscriptItem]
    /// 겹침 헤더 높이입니다. 첫 본문이 헤더 아래에서 시작하도록 그만큼 비웁니다.
    let topInset: CGFloat
    /// 생성 중입니다. 추천을 누르지 못하게 합니다.
    var isLocked = false
    /// 본문 이미지를 눌렀습니다. 인물 이미지인지 함께 넘깁니다.
    let onOpenImage: (URL, _ isCharacter: Bool) -> Void
    var onSuggestion: (ChatSuggestionIntent) -> Void = { _ in }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(items) { item in
                        row(item)
                    }
                }
                .padding(.top, topInset)
                .padding(.bottom, theme.spacing.screenBottom)
            }
            .scrollDismissesKeyboard(.never)
            .task {
                // 처음 한 번만 맞춥니다. 지연 목록은 큰 글자에서 높이를 짐작으로 잡아 한 번에 끝에 닿지 못할 수 있어
                // 그려진 뒤 한 번 더 맞춥니다. 그 뒤로는 사용자가 옮긴 위치를 끌어당기지 않습니다.
                guard hasTurns, let last = items.last?.id else { return }
                proxy.scrollTo(last, anchor: .bottom)
                await Task.yield()
                proxy.scrollTo(last, anchor: .bottom)
            }
        }
    }

    private var hasTurns: Bool {
        items.contains { if case .turn = $0 { true } else { false } }
    }

    @ViewBuilder
    private func row(_ item: ChatTranscriptItem) -> some View {
        switch item {
        case .aiNotice:
            Text(ChatText.aiNotice)
                .manyakTextStyle(theme.typography.bodySmall)
                .foregroundStyle(theme.colors.textSubtle)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, theme.spacing.gutter)
                .padding(.top, theme.spacing.passage)
        case .prologue(let prologue):
            ChatAIOutput(content: prologue, endingName: nil, onOpenImage: onOpenImage)
        case .turn(let turn):
            // 비어 있는 입력이나 응답은 빈 밴드와 여백을 남기지 않도록 그리지 않습니다.
            VStack(spacing: 0) {
                if !turn.userInput.isBlank { ChatUserBand(text: turn.userInput) }
                if !turn.aiOutput.isBlank {
                    ChatAIOutput(content: turn.aiOutput, endingName: turn.reachedEnding, onOpenImage: onOpenImage)
                }
            }
        case .generation(let generation):
            ChatGenerationBlock(generation: generation, onOpenImage: onOpenImage)
        case .regenerating(let turn, let generation):
            VStack(spacing: 0) {
                if !turn.userInput.isBlank { ChatUserBand(text: turn.userInput) }
                ChatGenerationBlock(generation: generation, onOpenImage: onOpenImage)
            }
        case .suggestions(let suggestions, let progress):
            ChatSuggestionArea(suggestions: suggestions, progress: progress, isLocked: isLocked, onIntent: onSuggestion)
        }
    }
}

/// 사용자 입력입니다. 말풍선이 아니라 화면 폭을 다 쓰는 밴드이며 AI 응답과는 바탕으로만 가릅니다.
struct ChatUserBand: View {
    @Environment(\.manyakTheme) private var theme

    let text: String

    var body: some View {
        ManyakEmphasizedText(text, style: theme.typography.bodyReading)
            .foregroundStyle(theme.colors.text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.vertical, theme.spacing.passage)
            .background(theme.colors.backgroundNeutral)
    }
}

/// 프롤로그와 AI 응답입니다. 바탕 없이 본문과 이미지 조각을 그립니다.
struct ChatAIOutput: View {
    @Environment(\.manyakTheme) private var theme

    let content: String
    let endingName: String?
    let onOpenImage: (URL, _ isCharacter: Bool) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let endingName {
                // 배지는 본문의 머리표지라 첫 조각과의 간격을 문단 간격보다 좁게 둡니다.
                ChatEndingBadge(name: endingName)
                    .padding(.bottom, theme.spacing.controlVertical)
            }
            segments
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.vertical, theme.spacing.passage)
    }

    private var segments: some View {
        VStack(alignment: .leading, spacing: theme.spacing.passage) {
            ForEach(Array(ManyakPassage.segments(content).enumerated()), id: \.offset) { index, segment in
                switch segment {
                case .text(let text):
                    ManyakEmphasizedText(text, style: theme.typography.bodyReading)
                        .foregroundStyle(theme.colors.text)
                        .frame(maxWidth: .infinity, alignment: .leading)
                case .characterImage(let name, let url):
                    ManyakCharacterImage(name: name, imageURL: url) { onOpenImage($0, true) }
                        .padding(.top, index == 0 ? 0 : theme.spacing.passage)
                case .sceneImage(let url):
                    ManyakCharacterImage(name: nil, imageURL: url) { onOpenImage($0, false) }
                        .padding(.top, index == 0 ? 0 : theme.spacing.passage)
                }
            }
        }
    }
}

/// 이 턴에서 도달한 엔딩입니다. 서버가 확정한 턴에만 그립니다. 긴 이름은 줄을 바꿉니다.
struct ChatEndingBadge: View {
    @Environment(\.manyakTheme) private var theme

    let name: String

    var body: some View {
        Text(ChatText.endingBadge(name))
            .manyakTextStyle(theme.typography.labelLarge)
            .foregroundStyle(theme.colors.textBrand)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, theme.spacing.controlVertical)
            .padding(.vertical, theme.spacing.inline)
            .background(theme.colors.backgroundBrandSubtle, in: theme.shapes.pill)
    }
}
