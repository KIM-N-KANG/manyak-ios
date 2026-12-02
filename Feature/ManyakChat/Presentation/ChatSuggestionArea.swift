import ManyakCommon
import ManyakDesignSystem
import SwiftUI

/// 마지막 턴 아래의 추천 입력입니다. 고르는 쪽이라 입력에 가깝게 오른쪽에 붙입니다.
///
/// 본문을 누르면 바로 보내고 연필 버튼은 입력에 채우기만 합니다. 추천을 만드는 동안은 골격 세 개, 만들지 못하면 안내와 다시 시도입니다.
struct ChatSuggestionArea: View {
    static let skeletonCount = 3
    /// 추천 본문이 차지하는 줄 폭의 비율입니다.
    static let itemWidthRatio: CGFloat = 0.8

    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let suggestions: ChatSuggestions
    let progress: ChatChoicesProgress?
    let isLocked: Bool
    let onIntent: (ChatSuggestionIntent) -> Void

    var body: some View {
        VStack(alignment: .trailing, spacing: theme.spacing.compact) {
            if suggestions.hasCandidate {
                if suggestions.showsHint { hint }
                ForEach(Array(suggestions.items.enumerated()), id: \.offset) { position, text in
                    if !text.isBlank {
                        row(text, position: position)
                    }
                }
            } else if case .failed = progress {
                failed
            } else if case .loading = progress {
                skeletons
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.vertical, theme.spacing.passage)
        .disabled(isLocked)
        // 잠긴 추천을 누른 탭이 대화의 빈 곳 탭으로 넘어가 헤더를 숨기지 않게 여기서 받습니다.
        .contentShape(Rectangle())
        .gesture(TapGesture(), including: isLocked ? .all : .subviews)
    }

    private func row(_ text: String, position: Int) -> some View {
        HStack(alignment: .center, spacing: theme.spacing.inline) {
            Spacer(minLength: 0)
            ManyakIconButton(
                .penCircle,
                accessibilityName: ChatText.suggestionFill,
                size: theme.sizes.controlSmall,
                iconSize: theme.sizes.iconSmall,
                scaledLike: theme.typography.bodyReadingSmall,
                tint: \.textSubtle
            ) {
                onIntent(.fill(position: position))
            }
            // 버튼이 여럿이라 어느 추천을 채우는지 함께 읽습니다.
            .accessibilityValue(text)
            Button {
                onIntent(.send(position: position))
            } label: {
                ManyakEmphasizedText(text, style: theme.typography.bodyReadingSmall)
                    .foregroundStyle(theme.colors.text)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, theme.spacing.controlHorizontal)
                    .padding(.vertical, theme.spacing.controlVertical)
                    .frame(minHeight: theme.sizes.input)
                    .background(theme.colors.backgroundNeutral, in: theme.shapes.control)
            }
            .buttonStyle(.manyakPressable(theme.shapes.control))
            .containerRelativeFrame(.horizontal) { width, _ in width * Self.itemWidthRatio }
        }
    }

    /// 처음 추천 위의 사용 안내입니다. 둘째 줄의 아이콘은 채우기 버튼과 같은 연필입니다.
    private var hint: some View {
        let parts = ChatText.suggestionHintAction.components(separatedBy: "%@")
        let side = theme.typography.labelSmall.scaled(theme.sizes.iconTiny, for: dynamicTypeSize)
        let color = theme.colors.textSubtle
        let pen = Image(size: CGSize(width: side, height: side), label: Text(ChatText.suggestionFill)) { context in
            // 아이콘 모양 안만 글자 색으로 칠합니다.
            let rect = CGRect(x: 0, y: 0, width: side, height: side)
            context.draw(Image(ManyakIcon.penCircle).resizable(), in: rect)
            context.blendMode = .sourceIn
            context.fill(Path(rect), with: .color(color))
        }
        let action =
            parts.count == 2
            ? Text("\(Text(parts[0]))\(pen)\(Text(parts[1]))") : Text(ChatText.suggestionHintAction)
        return VStack(alignment: .trailing, spacing: theme.spacing.hairline) {
            Text(ChatText.suggestionHintTitle)
            action
        }
        .manyakTextStyle(theme.typography.labelSmall)
        .foregroundStyle(color)
        .multilineTextAlignment(.trailing)
        .accessibilityElement(children: .combine)
    }

    private var failed: some View {
        VStack(alignment: .trailing, spacing: theme.spacing.compact) {
            Text(ChatText.choicesError)
                .manyakTextStyle(theme.typography.bodySmall)
                .foregroundStyle(theme.colors.textSubtle)
            ManyakButton(ChatText.retry, role: .neutral, controlSize: .small) {
                onIntent(.retry)
            }
        }
    }

    private var skeletons: some View {
        VStack(alignment: .trailing, spacing: theme.spacing.compact) {
            ForEach(0..<Self.skeletonCount, id: \.self) { _ in
                ManyakSkeletonBlock(shape: theme.shapes.control)
                    .frame(height: theme.sizes.input)
                    .containerRelativeFrame(.horizontal) { width, _ in width * Self.itemWidthRatio }
            }
        }
        .manyakSkeletonPulse()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ChatText.choicesLoading)
    }
}
