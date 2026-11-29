import ManyakDesignSystem
import SwiftUI

/// 주변 인물 구획입니다. 한 번에 한 인물을 카드로 크게 보이고, 인물이 둘 이상이면 위 썸네일 줄에서 고릅니다.
///
/// 카드를 좌우로 밀거나 이미지 좌우의 이전, 다음 버튼으로 옆 인물로 넘어갑니다. 고른 인물은 화면 상태입니다.
struct StoryCharacterSection: View {
    @Environment(\.manyakTheme) private var theme
    @State private var selected = 0

    let characters: [StoryDetail.Character]
    let onOpenImage: (URL) -> Void

    var body: some View {
        let index = min(selected, characters.count - 1)
        VStack(spacing: theme.spacing.dense) {
            if characters.count > 1 {
                StoryCharacterPicker(characters: characters, selected: index) { selected = $0 }
            }
            StoryCharacterCard(
                character: characters[index],
                hasPrevious: index > 0,
                hasNext: index < characters.count - 1,
                onMove: { move(by: $0) },
                onOpenImage: onOpenImage
            )
            .padding(.horizontal, theme.spacing.gutter)
            .id(index)
            .transition(.opacity)
        }
        .onChange(of: characters.count) { _, count in selected = min(selected, max(0, count - 1)) }
    }

    private func move(by step: Int) {
        let next = selected + step
        guard characters.indices.contains(next) else { return }
        withAnimation(.easeInOut(duration: Double(theme.motion.elementEnterMillis) / 1000)) { selected = next }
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
                .padding(.horizontal, theme.spacing.gutter - theme.sizes.selectionBorderWidth)
            }
            .onScrollGeometryChange(for: ScrollEdges.self) { geometry in
                ScrollEdges(
                    hasLeading: geometry.contentOffset.x > geometry.contentInsets.leading + 1,
                    hasTrailing: geometry.contentOffset.x + geometry.containerSize.width < geometry.contentSize.width
                        - 1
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
    let hasPrevious: Bool
    let hasNext: Bool
    let onMove: (Int) -> Void
    let onOpenImage: (URL) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            image
                .overlay(alignment: .leading) { moveButton(step: -1, isShown: hasPrevious) }
                .overlay(alignment: .trailing) { moveButton(step: 1, isShown: hasNext) }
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
        .background(theme.colors.surfaceRaised)
        .clipShape(theme.shapes.overlay)
        .overlay { theme.shapes.overlay.strokeBorder(theme.colors.border, lineWidth: theme.sizes.borderWidth) }
        // 바깥 세로 스크롤을 막지 않도록 함께 인식합니다. 가로로 충분히 밀었을 때만 인물을 넘깁니다.
        .simultaneousGesture(swipe)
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
                    .accessibilityLabel(ManyakCharacterImage.openLabel(name: character.name))
                } else {
                    ManyakStoryCoverPlaceholder()
                        .accessibilityLabel(StoryDetailText.characterImageMissing(character.name))
                }
            }
            .background(theme.colors.backgroundNeutral)
    }

    /// 이미지 좌우 끝의 세로 띠 전체가 누르는 자리입니다. 원을 조금 빗나가도 확대 대신 인물을 넘깁니다.
    @ViewBuilder
    private func moveButton(step: Int, isShown: Bool) -> some View {
        if isShown {
            Button {
                onMove(step)
            } label: {
                Image(ManyakIcon.chevronRight)
                    .resizable()
                    .frame(width: theme.sizes.icon, height: theme.sizes.icon)
                    .rotationEffect(.degrees(step < 0 ? 180 : 0))
                    .foregroundStyle(theme.colors.textOnImage)
                    .frame(width: theme.sizes.controlSmall, height: theme.sizes.controlSmall)
                    .background(theme.colors.backgroundOnImage, in: theme.shapes.pill)
                    .background(.ultraThinMaterial, in: theme.shapes.pill)
                    .frame(width: theme.sizes.control, alignment: .center)
                    .frame(maxHeight: .infinity)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(step < 0 ? StoryDetailText.characterPrevious : StoryDetailText.characterNext)
        }
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: theme.spacing.passage)
            .onEnded { value in
                let horizontal = value.translation.width
                guard abs(horizontal) > abs(value.translation.height), abs(horizontal) > theme.sizes.control else {
                    return
                }
                onMove(horizontal < 0 ? 1 : -1)
            }
    }
}
