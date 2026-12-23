import ManyakDesignSystem
import SwiftUI

/// 주변 인물 구획입니다. 한 번에 한 인물을 카드로 크게 보이고, 인물이 둘 이상이면 위 썸네일 줄에서 고릅니다.
///
/// 카드를 밀거나 이미지 좌우의 버튼을 눌러도 옆 인물로 넘어갑니다. 멈춰 있을 때는 옆 카드가 보이지 않습니다.
/// 고른 인물은 화면 상태입니다.
struct StoryCharacterSection: View {
    @Environment(\.manyakTheme) private var theme
    @State private var selected = 0
    /// 카드 줄의 스크롤 위치입니다. 레이아웃을 다시 잡는 동안 nil이 될 수 있어 선택은 마지막 값을 따로 둡니다.
    @State private var position: Int? = 0

    let characters: [StoryDetail.Character]
    let onOpenImage: (URL) -> Void

    var body: some View {
        let index = min(selected, characters.count - 1)
        VStack(spacing: theme.spacing.dense) {
            if characters.count > 1 {
                StoryCharacterPicker(characters: characters, selected: index, onSelect: select)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                // 카드 높이를 가장 긴 카드에 맞춰 넘길 때 줄 높이가 튀지 않게 합니다.
                HStack(alignment: .top, spacing: 0) {
                    ForEach(Array(characters.enumerated()), id: \.offset) { offset, character in
                        StoryCharacterCard(
                            character: character,
                            onOpenImage: onOpenImage,
                            onPrevious: offset > 0 ? { select(offset - 1) } : nil,
                            onNext: offset < characters.count - 1 ? { select(offset + 1) } : nil
                        )
                        // 좌우 여백을 칸 안에 두어 칸이 화면 폭을 채우게 합니다. 줄에 두면 옆 카드 끝이 여백에 보입니다.
                        .padding(.horizontal, theme.spacing.gutter)
                        .containerRelativeFrame(.horizontal)
                        .id(offset)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
            .scrollPosition(id: $position)
            .onChange(of: position) { _, value in
                if let value { selected = value }
            }
            .scrollDisabled(characters.count < 2)
        }
        .onChange(of: characters.count) { _, count in selected = min(selected, max(0, count - 1)) }
    }

    private func select(_ index: Int) {
        withAnimation(.easeInOut(duration: Double(theme.motion.elementEnterMillis) / 1000)) {
            position = index
            selected = index
        }
    }
}

/// 인물 썸네일 줄입니다. 화면 폭에 세 장 반이 보여 뒤에 더 있음을 알립니다. 고른 썸네일을 줄 가운데로 옮깁니다.
private struct StoryCharacterPicker: View {
    @Environment(\.manyakTheme) private var theme
    @State private var width: CGFloat = 0

    let characters: [StoryDetail.Character]
    let selected: Int
    let onSelect: (Int) -> Void

    var body: some View {
        // 이미지 폭으로 세 장 반을 맞춥니다. 칸에는 선택 테두리 자리가 양쪽에 더 있어 칸 사이와 줄 여백에서 그만큼 뺍니다.
        let border = theme.sizes.selectionBorderWidth
        let imageWidth = max(0, (width - theme.spacing.gutter * 2 - theme.spacing.compact * 3) / 3.5)
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: theme.spacing.compact - border * 2) {
                    ForEach(Array(characters.enumerated()), id: \.offset) { index, character in
                        Button {
                            onSelect(index)
                        } label: {
                            StoryCharacterThumbnail(character: character, isSelected: index == selected)
                                .frame(width: imageWidth + border * 2)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(character.name)
                        .accessibilityAddTraits(index == selected ? [.isSelected, .isButton] : .isButton)
                        .id(index)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, theme.spacing.gutter - border, for: .scrollContent)
            // 손을 떼면 썸네일 하나의 앞 끝에 맞춰 멈춥니다.
            .scrollTargetBehavior(.viewAligned)
            .onChange(of: selected) { _, index in
                withAnimation(.easeInOut(duration: Double(theme.motion.elementExitMillis) / 1000)) {
                    proxy.scrollTo(index, anchor: .center)
                }
            }
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
    }
}

private struct StoryCharacterThumbnail: View {
    @Environment(\.manyakTheme) private var theme

    let character: StoryDetail.Character
    let isSelected: Bool

    var body: some View {
        Color.clear
            .aspectRatio(4 / 3, contentMode: .fit)
            .overlay {
                if let url = character.imageURL.flatMap(ManyakImageURL.characterImage) {
                    ManyakRemoteImage(url: url)
                } else {
                    ManyakStoryCoverPlaceholder()
                }
            }
            .background(theme.colors.backgroundNeutral)
            .clipShape(theme.shapes.thumbnail)
            .overlay { theme.shapes.thumbnail.strokeBorder(theme.colors.border, lineWidth: theme.sizes.borderWidth) }
            .padding(theme.sizes.selectionBorderWidth)
            .overlay {
                RoundedRectangle(
                    cornerRadius: theme.shapes.thumbnail.cornerSize.width + theme.sizes.selectionBorderWidth
                )
                .strokeBorder(theme.colors.text, lineWidth: theme.sizes.selectionBorderWidth)
                .opacity(isSelected ? 1 : 0)
            }
            .opacity(isSelected ? 1 : 0.5)
            .animation(.easeInOut(duration: Double(theme.motion.elementExitMillis) / 1000), value: isSelected)
    }
}

/// 인물 카드입니다. 위에 원본 전체를 담은 4:3 이미지, 구분선 아래 이름과 소개를 둡니다.
private struct StoryCharacterCard: View {
    @Environment(\.manyakTheme) private var theme
    @State private var failedURL: URL?

    let character: StoryDetail.Character
    let onOpenImage: (URL) -> Void
    /// 첫 인물이면 nil이고 버튼을 두지 않습니다.
    let onPrevious: (() -> Void)?
    /// 마지막 인물이면 nil이고 버튼을 두지 않습니다.
    let onNext: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            image
            theme.colors.border.frame(height: theme.sizes.borderWidth)
            VStack(alignment: .leading, spacing: theme.spacing.inline) {
                Text(character.name)
                    .manyakTextStyle(theme.typography.bodyLargeStrong)
                    .foregroundStyle(theme.colors.text)
                if let description = character.description {
                    Text(description)
                        .manyakTextStyle(theme.typography.bodyMedium)
                        .foregroundStyle(theme.colors.text)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.vertical, theme.spacing.controlHorizontal)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(theme.colors.surfaceRaised)
        .clipShape(theme.shapes.overlay)
        .overlay { theme.shapes.overlay.strokeBorder(theme.colors.border, lineWidth: theme.sizes.borderWidth) }
    }

    /// 인물마다 카드 높이가 달라져 튀지 않게 4:3 자리를 늘 지킵니다. 없거나 받지 못하면 기본 심벌을 둡니다.
    private var image: some View {
        let url = character.imageURL.flatMap(ManyakImageURL.characterImage)
        return Color.clear
            .aspectRatio(4 / 3, contentMode: .fit)
            .overlay {
                if let url, failedURL != url {
                    Button {
                        onOpenImage(url)
                    } label: {
                        ManyakRemoteImage(url: url, contentMode: .fit, onFailure: { failedURL = url })
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .manyakImageViewerSource()
                    .accessibilityLabel(ManyakCharacterImage.openLabel(name: character.name))
                } else {
                    ManyakStoryCoverPlaceholder()
                        .accessibilityLabel(StoryDetailText.characterImageMissing(character.name))
                }
            }
            .background(theme.colors.backgroundNeutral)
            .overlay(alignment: .leading) {
                if let onPrevious {
                    StoryCharacterStepButton(
                        name: StoryDetailText.characterPrevious,
                        isBackward: true,
                        action: onPrevious
                    )
                }
            }
            .overlay(alignment: .trailing) {
                if let onNext {
                    StoryCharacterStepButton(name: StoryDetailText.characterNext, isBackward: false, action: onNext)
                }
            }
    }
}

/// 인물 이미지 위 좌우의 이전, 다음 버튼입니다.
///
/// 보이는 원보다 넓게 이미지 끝의 세로 띠 전체를 누르는 자리로 씁니다. 원을 조금 빗나가 눌러도 이미지 뷰어가 열리지 않습니다.
private struct StoryCharacterStepButton: View {
    @Environment(\.manyakTheme) private var theme

    let name: String
    let isBackward: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(ManyakIcon.chevronRight)
                .resizable()
                .renderingMode(.template)
                .frame(width: theme.sizes.icon, height: theme.sizes.icon)
                .rotationEffect(.degrees(isBackward ? 180 : 0))
                .foregroundStyle(theme.colors.textOnImage)
                .frame(width: theme.sizes.controlSmall, height: theme.sizes.controlSmall)
                .manyakCoverBadgeBackground(in: theme.shapes.pill)
                .padding(.horizontal, theme.spacing.compact)
                .frame(maxHeight: .infinity)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
    }
}
