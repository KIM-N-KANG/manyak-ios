import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 대화 영역입니다. AI 생성 안내, 프롤로그, 턴 순서로 그립니다.
///
/// 턴이 있으면 마지막 메시지에서, 없으면 프롤로그에서 시작합니다.
struct ChatTranscript: View {
    @Environment(\.manyakTheme) private var theme
    @State private var hasPlacedEntry = false

    let items: [ChatTranscriptItem]
    /// 겹침 헤더 높이입니다. 첫 본문이 헤더 아래에서 시작하도록 그만큼 비웁니다.
    let topInset: CGFloat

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
            .onAppear { placeEntry(proxy) }
        }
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
            ChatAIOutput(content: prologue, endingName: nil)
        case .turn(let turn):
            VStack(spacing: 0) {
                ChatUserBand(text: turn.userInput)
                ChatAIOutput(content: turn.aiOutput, endingName: turn.reachedEnding)
            }
        }
    }

    /// 진입 위치는 한 번만 정합니다. 그 뒤로는 사용자가 옮긴 위치를 그대로 둡니다.
    private func placeEntry(_ proxy: ScrollViewProxy) {
        guard !hasPlacedEntry else { return }
        hasPlacedEntry = true
        let hasTurns = items.contains { if case .turn = $0 { true } else { false } }
        guard hasTurns, let last = items.last else { return }
        proxy.scrollTo(last.id, anchor: .bottom)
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
                    ManyakCharacterImage(name: name, imageURL: url, onOpen: { _ in })
                        .padding(.top, index == 0 ? 0 : theme.spacing.passage)
                case .sceneImage(let url):
                    ManyakCharacterImage(name: nil, imageURL: url, onOpen: { _ in })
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
