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
        .navigationTitle(CreateText.text("general_method_title"))
        .toolbarTitleDisplayMode(.inline)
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
        .buttonStyle(.manyakPressedOverlay(theme.shapes.overlay))
        .accessibilityElement(children: .combine)
    }
}

/// 간편 제작 장면입니다. 흰 시트 위에 단계 막대와 장르 칩, 고른 칩 세 개를 둡니다.
private struct SimpleMethodArt: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        MethodArtSheet { unit in
            VStack(alignment: .leading, spacing: unit * 3) {
                HStack(spacing: unit * 1.2) {
                    Capsule().fill(theme.colors.brand)
                    Capsule().fill(theme.colors.border)
                    Capsule().fill(theme.colors.border)
                }
                .frame(height: unit * 0.9)
                Text(CreateText.text("create_method_art_genre_label"))
                    .manyakTextStyle(theme.typography.labelLarge)
                    .foregroundStyle(theme.colors.text)
                let picked = Set(CreateText.array("create_method_art_picked_genres", count: 3))
                ManyakFlowLayout(horizontalSpacing: unit * 1.6, verticalSpacing: unit * 1.6) {
                    ForEach(CreateText.array("create_method_art_genres", count: 6), id: \.self) { genre in
                        let on = picked.contains(genre)
                        Text(genre)
                            .manyakTextStyle(theme.typography.labelSmall)
                            .foregroundStyle(on ? theme.colors.textBrand : theme.colors.text)
                            .padding(.horizontal, unit * 2.4)
                            .padding(.vertical, unit * 1.4)
                            .background(
                                on ? theme.colors.backgroundBrandSubtle : theme.colors.surfaceRaised,
                                in: theme.shapes.menuItem
                            )
                            .overlay {
                                theme.shapes.menuItem.strokeBorder(
                                    on ? theme.colors.borderBrand : theme.colors.border,
                                    lineWidth: theme.sizes.borderWidth
                                )
                            }
                    }
                }
            }
        }
    }
}

/// 일반 제작 장면입니다. 흰 시트 위에 제목, 한 줄 소개, 인물 칸이 채워진 폼을 둡니다.
private struct GeneralMethodArt: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        MethodArtSheet { unit in
            VStack(alignment: .leading, spacing: unit * 1.8) {
                field(unit, label: "create_method_art_title_label", value: CreateText.text("create_method_art_title"))
                field(unit, label: "create_method_art_intro_label", value: CreateText.text("create_method_art_intro"))
                Text(CreateText.text("create_method_art_characters_label"))
                    .manyakTextStyle(theme.typography.labelSmall)
                    .foregroundStyle(theme.colors.textSubtle)
                HStack(spacing: unit * 3) {
                    let avatars = CreateText.array("create_method_art_character_avatars", count: 2)
                    let names = CreateText.array("create_method_art_character_names", count: 2)
                    ForEach(0..<2, id: \.self) { index in
                        HStack(spacing: unit * 1.2) {
                            Text(avatars[index])
                                .manyakTextStyle(theme.typography.labelSmall)
                                .foregroundStyle(index == 0 ? theme.colors.textBrand : theme.colors.textSubtle)
                                .frame(width: unit * 6.4, height: unit * 6.4)
                                .background(
                                    index == 0 ? theme.colors.backgroundBrandSubtle : theme.colors.backgroundNeutral,
                                    in: Circle()
                                )
                            Text(names[index])
                                .manyakTextStyle(theme.typography.labelSmall)
                                .foregroundStyle(theme.colors.text)
                                .lineLimit(1)
                        }
                    }
                }
            }
        }
    }

    private func field(_ unit: CGFloat, label: String.LocalizationValue, value: String) -> some View {
        VStack(alignment: .leading, spacing: unit * 0.8) {
            Text(CreateText.text(label))
                .manyakTextStyle(theme.typography.labelSmall)
                .foregroundStyle(theme.colors.textSubtle)
            Text(value)
                .manyakTextStyle(theme.typography.labelSmall)
                .foregroundStyle(theme.colors.text)
                .lineLimit(1)
                .padding(.horizontal, unit * 2)
                .padding(.vertical, unit * 1.6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay {
                    theme.shapes.menuItem.strokeBorder(theme.colors.border, lineWidth: theme.sizes.borderWidth)
                }
        }
    }
}

/// 장면 바탕입니다. 카드 폭의 1%를 단위로 흰 시트를 위에서 내려 아래로 넘치게 둡니다. Android의 움직이는 장면 대신
/// 마지막 장면을 멈춘 채 그립니다.
private struct MethodArtSheet<Content: View>: View {
    @Environment(\.manyakTheme) private var theme
    let content: (CGFloat) -> Content

    init(@ViewBuilder content: @escaping (CGFloat) -> Content) {
        self.content = content
    }

    var body: some View {
        GeometryReader { proxy in
            let unit = min(proxy.size.width, proxy.size.height * 4 / 3) / 100
            ZStack(alignment: .top) {
                theme.colors.backgroundNeutral
                content(unit)
                    .padding(.horizontal, unit * 5.5)
                    .padding(.top, unit * 5)
                    .frame(width: proxy.size.width * 0.84, height: proxy.size.height, alignment: .topLeading)
                    .background(theme.colors.surface, in: theme.shapes.card)
                    .padding(.top, unit * 7)
            }
            // 장식 그림이라 기기 글자 크기를 따르지 않고 카드 크기에 맞춥니다.
            .dynamicTypeSize(.large)
        }
    }
}
