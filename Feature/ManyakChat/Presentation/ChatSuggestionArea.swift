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

    let suggestions: ChatSuggestions
    let progress: ChatChoicesProgress?
    let isLocked: Bool
    let onIntent: (ChatSuggestionIntent) -> Void

    var body: some View {
        VStack(alignment: .trailing, spacing: theme.spacing.compact) {
            if suggestions.hasCandidate {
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
    }

    private func row(_ text: String, position: Int) -> some View {
        HStack(alignment: .center, spacing: theme.spacing.inline) {
            Spacer(minLength: 0)
            ManyakIconButton(
                .penCircle,
                accessibilityName: ChatText.suggestionFill,
                size: theme.sizes.controlSmall,
                iconSize: theme.sizes.iconSmall,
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
            .buttonStyle(.manyakPressedOverlay(theme.shapes.control))
            .containerRelativeFrame(.horizontal) { width, _ in width * Self.itemWidthRatio }
        }
    }

    private var failed: some View {
        VStack(alignment: .trailing, spacing: theme.spacing.compact) {
            Text(ChatText.choicesError)
                .manyakTextStyle(theme.typography.bodySmall)
                .foregroundStyle(theme.colors.textSubtle)
            Button {
                onIntent(.retry)
            } label: {
                Text(ChatText.retry)
                    .manyakTextStyle(theme.typography.labelSmall)
                    .foregroundStyle(theme.colors.text)
                    .padding(.horizontal, theme.spacing.component)
                    .frame(minHeight: theme.sizes.controlSmall)
                    .background(theme.colors.surfaceRaised, in: theme.shapes.menuItem)
                    .overlay {
                        theme.shapes.menuItem.strokeBorder(theme.colors.border, lineWidth: theme.sizes.borderWidth)
                    }
            }
            .buttonStyle(.manyakPressedOverlay(theme.shapes.menuItem))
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
