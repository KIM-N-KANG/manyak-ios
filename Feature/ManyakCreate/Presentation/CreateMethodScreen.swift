import ManyakAnalytics
import ManyakDesignSystem
import SwiftUI

/// 제작 방식 선택입니다. 간편 제작과 일반 제작 카드 둘을 세로 가운데에 둡니다. 시스템 뒤로 버튼으로 돌아갑니다.
public struct CreateMethodScreen: View {
    @Environment(\.manyakTheme) private var theme
    private let analytics: any AnalyticsTracking
    private let onSelectSimple: () -> Void
    private let onSelectGeneral: () -> Void

    public init(
        analytics: any AnalyticsTracking,
        onSelectSimple: @escaping () -> Void,
        onSelectGeneral: @escaping () -> Void
    ) {
        self.analytics = analytics
        self.onSelectSimple = onSelectSimple
        self.onSelectGeneral = onSelectGeneral
    }

    public var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: theme.spacing.gutter) {
                    MethodCard(
                        title: CreateText.text("general_method_simple"),
                        description: CreateText.text("general_method_simple_description"),
                        height: cardHeight(proxy.size.height)
                    ) {
                        SimpleMethodArt()
                    } action: {
                        analytics.track(.methodOptionSelected("simple"))
                        onSelectSimple()
                    }
                    MethodCard(
                        title: CreateText.text("general_method_general"),
                        description: CreateText.text("general_method_general_description"),
                        height: cardHeight(proxy.size.height)
                    ) {
                        GeneralMethodArt()
                    } action: {
                        analytics.track(.methodOptionSelected("general"))
                        onSelectGeneral()
                    }
                }
                .padding([.horizontal, .bottom], theme.spacing.gutter)
                .frame(minHeight: proxy.size.height)
            }
        }
        .background(theme.colors.surface)
        .createLeadingTitle(CreateText.text("general_method_title"))
    }

    /// 두 카드가 화면을 나눠 갖되 작은 화면과 큰 화면에서 너무 작거나 커지지 않게 묶습니다.
    private func cardHeight(_ available: CGFloat) -> CGFloat {
        let half = (available - theme.spacing.gutter * 2) / 2
        return min(max(half, theme.sizes.createMethodCardMinHeight), theme.sizes.createMethodCardMaxHeight)
    }
}

private struct MethodCard<Art: View>: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let title: String
    let description: String
    let height: CGFloat
    @ViewBuilder let art: Art
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                art
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    // 접근성 글자 크기에서는 글이 늘어나도록 그림 높이를 카드 절반으로 묶습니다.
                    .frame(height: dynamicTypeSize.isAccessibilitySize ? height / 2 : nil)
                    .clipped()
                    .accessibilityHidden(true)
                Rectangle().fill(theme.colors.border).frame(height: theme.sizes.borderWidth)
                VStack(alignment: .leading, spacing: theme.spacing.inline) {
                    Text(title)
                        .manyakTextStyle(theme.typography.bodyLargeStrong)
                        .foregroundStyle(theme.colors.text)
                    Text(description)
                        .manyakTextStyle(theme.typography.bodyMedium)
                        .foregroundStyle(theme.colors.textSubtle)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, theme.spacing.gutter)
                .padding(.vertical, theme.spacing.controlHorizontal)
            }
            .frame(
                minHeight: dynamicTypeSize.isAccessibilitySize ? height : nil,
                maxHeight: dynamicTypeSize.isAccessibilitySize ? nil : height
            )
            .frame(height: dynamicTypeSize.isAccessibilitySize ? nil : height)
            .background(theme.colors.surfaceRaised, in: theme.shapes.overlay)
            .clipShape(theme.shapes.overlay)
            .overlay { theme.shapes.overlay.strokeBorder(theme.colors.border, lineWidth: theme.sizes.borderWidth) }
            .contentShape(theme.shapes.overlay)
        }
        .buttonStyle(.manyakPressable(theme.shapes.overlay))
        .accessibilityElement(children: .combine)
    }
}
