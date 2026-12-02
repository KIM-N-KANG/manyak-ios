import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 대화 영역입니다. AI 생성 안내, 프롤로그, 턴 순서로 그립니다.
///
/// 턴이 있으면 끝에서, 없으면 프롤로그에서 시작합니다. 새 턴을 보내면 사용자 입력을 맨 위에 붙이고 그 아래를 비워 두며,
/// 응답이 붙어도 따라 내려가지 않습니다. 사용자가 옮긴 위치는 생성이 끝난 뒤에도 그대로 둡니다.
struct ChatTranscript: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let items: [ChatTranscriptItem]
    /// 맨 위에 붙일 진행 항목입니다. 생성이 시작되면 생기고 끝나면 사라집니다.
    let anchorItem: String?
    /// 생성 중입니다. 추천을 누르지 못하게 합니다.
    var isLocked = false
    /// 본문 이미지를 눌렀습니다. 인물 이미지인지 함께 넘깁니다.
    let onOpenImage: (URL, _ isCharacter: Bool) -> Void
    var onSuggestion: (ChatSuggestionIntent) -> Void = { _ in }

    @State private var position = ScrollPosition(idType: String.self)
    @State private var frame: ChatScrollFrame?
    @State private var pad = ChatAnchorPad()
    /// 그려진 항목의 높이입니다. 앵커 항목부터 끝까지의 높이를 셉니다.
    @State private var rowHeights: [String: CGFloat] = [:]
    /// 진입 위치를 맞췄습니다. 그 뒤로는 사용자가 옮긴 위치를 끌어당기지 않습니다.
    @State private var hasSettled = false
    /// 턴이 있는 방에 들어와 끝에 붙여 둔 동안입니다. 사용자가 움직이거나 새 턴을 보내면 풀립니다.
    @State private var isPinnedToEnd = false

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(items) { item in
                    row(item)
                        .onGeometryChange(for: CGFloat.self, of: \.size.height) { rowHeights[item.id] = $0 }
                }
                Color.clear
                    .frame(height: padHeight)
                    .accessibilityHidden(true)
            }
        }
        .scrollPosition($position)
        .scrollDismissesKeyboard(.never)
        .onScrollGeometryChange(for: ChatScrollFrame.self, of: ChatScrollFrame.init) { old, new in
            scrolled(from: old, to: new)
        }
        .onChange(of: anchorItem, initial: true) { _, item in anchorChanged(to: item) }
        .onChange(of: pad.anchoredItem.map(tailHeight(from:))) { _, height in
            guard let height else { return }
            pad.fit(visibleHeight: frame?.visibleHeight ?? 0, tailHeight: height)
        }
        .onChange(of: items.map(\.id)) { _, ids in
            // 사라진 항목의 높이를 지워 같은 ID로 다시 생기는 진행 블록이 지난 높이를 쓰지 않게 합니다.
            rowHeights = rowHeights.filter { ids.contains($0.key) }
        }
        .overlay(alignment: .bottom) { scrollToBottomButton }
        // 턴이 있으면 끝에서, 없으면 맨 위 프롤로그에서 엽니다. 진행 중 생성이 있으면 앵커가 위치를 다시 정합니다.
        .defaultScrollAnchor(hasTurns ? .bottom : .top, for: .initialOffset)
        .task {
            guard !hasSettled else { return }
            hasSettled = true
            isPinnedToEnd = anchorItem == nil && hasTurns
        }
    }

    private var hasTurns: Bool {
        items.contains { if case .turn = $0 { true } else { false } }
    }

    /// 대화 끝 빈 공간의 실제 높이입니다. 앵커가 없을 때도 기본 여백은 남깁니다.
    private var padHeight: CGFloat {
        max(theme.spacing.screenBottom, pad.height)
    }

    /// 앵커 항목부터 끝까지의 높이입니다. 아직 그려지지 않은 항목은 0으로 셉니다.
    private func tailHeight(from item: String) -> CGFloat {
        guard let start = items.firstIndex(where: { $0.id == item }) else { return 0 }
        return items[start...].reduce(0) { $0 + (rowHeights[$1.id] ?? 0) }
    }

    private func anchorChanged(to item: String?) {
        guard let item else {
            pad.release()
            return
        }
        guard item != pad.anchoredItem else { return }
        hasSettled = true
        isPinnedToEnd = false
        pad.anchor(item, visibleHeight: frame?.visibleHeight ?? 0, tailHeight: tailHeight(from: item))
        // 깐 빈 공간이 그려진 뒤에 올려야 끝에 걸리지 않고 맨 위까지 올라갑니다.
        Task {
            await Task.yield()
            position.scrollTo(id: item, anchor: .top)
        }
    }

    private func scrolled(from old: ChatScrollFrame, to new: ChatScrollFrame) {
        frame = new
        guard hasSettled else { return }
        if isPinnedToEnd {
            // 지연 목록은 그려 보기 전 항목 높이를 짐작으로 잡아, 큰 글자에서는 실제 높이를 잴 때마다 끝이 멀어집니다.
            // 사용자가 처음 움직일 때까지 끝에 붙여 둡니다.
            if position.isPositionedByUser {
                isPinnedToEnd = false
            } else if new.canScrollDown {
                position.scrollTo(edge: .bottom)
                return
            }
        }
        if abs(old.visibleHeight - new.visibleHeight) > 0.5 {
            // 키보드, 입력 영역이나 헤더 높이가 바뀌었습니다.
            if let anchored = pad.anchoredItem {
                pad.fit(visibleHeight: new.visibleHeight, tailHeight: tailHeight(from: anchored))
                if !position.isPositionedByUser { position.scrollTo(id: anchored, anchor: .top) }
            } else {
                position.scrollTo(y: new.scrollYKeepingBottom(after: old))
            }
            return
        }
        pad.reclaim(visiblePadHeight: new.visiblePadHeight(pad: padHeight))
    }

    private var scrollToBottomButton: some View {
        let isVisible = frame?.canScrollDown == true
        return Group {
            if isVisible {
                Button {
                    withAnimation(.easeOut(duration: Double(theme.motion.elementEnterMillis) / 1000)) {
                        position.scrollTo(edge: .bottom)
                    }
                } label: {
                    Image(ManyakIcon.angleDown)
                        .resizable()
                        .frame(width: theme.sizes.toolbarIcon, height: theme.sizes.toolbarIcon)
                        .foregroundStyle(theme.colors.text)
                        // 유리 바탕이 둘레에 여백을 더해 터치 영역은 44pt를 넘습니다.
                        .frame(width: theme.sizes.controlSmall, height: theme.sizes.controlSmall)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel(ChatText.scrollToBottom)
                .padding(.bottom, theme.spacing.gutter)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(
            isVisible
                ? .easeOut(duration: Double(theme.motion.elementEnterMillis) / 1000)
                : .easeIn(duration: Double(theme.motion.elementExitMillis) / 1000),
            value: isVisible
        )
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
