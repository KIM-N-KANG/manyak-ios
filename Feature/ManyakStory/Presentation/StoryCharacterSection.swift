import ManyakDesignSystem
import SwiftUI

/// 주변 인물 구획입니다. 한 번에 한 인물을 카드로 크게 보이고, 인물이 둘 이상이면 위 썸네일 줄에서 고릅니다.
///
/// 카드 줄은 가로로 밀면 손가락을 따라오고 손을 떼면 카드 하나에 맞춰 멈춥니다. 고른 인물은 화면 상태입니다.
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
                StoryCharacterPicker(characters: characters, selected: index) { next in
                    withAnimation(.easeInOut(duration: Double(theme.motion.elementEnterMillis) / 1000)) {
                        position = next
                        selected = next
                    }
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                // 카드 높이를 가장 긴 카드에 맞춰 넘길 때 줄 높이가 튀지 않게 합니다.
                HStack(alignment: .top, spacing: theme.spacing.compact) {
                    ForEach(Array(characters.enumerated()), id: \.offset) { offset, character in
                        StoryCharacterCard(character: character, onOpenImage: onOpenImage)
                            .containerRelativeFrame(.horizontal)
                            .id(offset)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, theme.spacing.gutter, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned(limitBehavior: .alwaysByOne))
            .scrollPosition(id: $position)
            .onChange(of: position) { _, value in
                if let value { selected = value }
            }
            .scrollDisabled(characters.count < 2)
        }
        .onChange(of: characters.count) { _, count in selected = min(selected, max(0, count - 1)) }
    }
}

/// 인물 썸네일 줄입니다. 화면 폭에 세 장 반이 보여 뒤에 더 있음을 알립니다. 고른 썸네일을 줄 가운데로 옮깁니다.
private struct StoryCharacterPicker: View {
    @Environment(\.manyakTheme) private var theme
    @State private var width: CGFloat = 0
    /// 왼쪽, 오른쪽에 더 볼 썸네일이 남았는지입니다. 남은 쪽 가장자리를 투명하게 지워 줄이 이어짐을 알립니다.
    @State private var edges = ScrollEdges()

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
            .onScrollGeometryChange(for: ScrollEdges.self) { geometry in
                ScrollEdges(
                    hasLeading: geometry.visibleRect.minX > 1,
                    hasTrailing: geometry.visibleRect.maxX < geometry.contentSize.width - 1
                )
            } action: { _, value in
                withAnimation(.easeInOut(duration: Double(theme.motion.elementEnterMillis) / 1000)) { edges = value }
            }
            .mask {
                // 가리개는 불투명도만 씁니다. 색은 아무 불투명 토큰이나 같습니다.
                let opaque = theme.colors.text
                HStack(spacing: 0) {
                    LinearGradient(colors: [opaque.opacity(0), opaque], startPoint: .leading, endPoint: .trailing)
                        .frame(width: edges.hasLeading ? theme.sizes.edgeFadeWidth : 0)
                    opaque
                    LinearGradient(colors: [opaque, opaque.opacity(0)], startPoint: .leading, endPoint: .trailing)
                        .frame(width: edges.hasTrailing ? theme.sizes.edgeFadeWidth : 0)
                }
            }
            .onChange(of: selected) { _, index in
                withAnimation(.easeInOut(duration: Double(theme.motion.elementExitMillis) / 1000)) {
                    proxy.scrollTo(index, anchor: .center)
                }
            }
        }
        .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
    }
}

private struct ScrollEdges: Equatable {
    var hasLeading = false
    var hasTrailing = false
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
    }
}
