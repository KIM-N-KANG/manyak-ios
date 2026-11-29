import ManyakDesignSystem
import SwiftUI

/// 프로필 이미지 프리셋 시트입니다. 제목은 고정하고 4열 격자만 화면의 70% 안에서 스크롤합니다.
///
/// 고르면 미리보기만 바꾸고 시트를 닫습니다. 저장은 "저장하기"에서 합니다.
struct ProfilePresetSheet: View {
    @Environment(\.manyakTheme) private var theme
    @State private var gridHeight: CGFloat = 0

    let load: ProfileEditLoad
    let presets: [ProfilePreset]
    /// 지금 미리보기의 이미지 주소입니다. 같은 주소의 칸이 선택 상태입니다. 일치하는 칸이 없으면 미선택입니다.
    let selectedURL: URL?
    let maxGridHeight: CGFloat
    let onSelect: (ProfilePreset) -> Void
    let onRetry: () -> Void

    /// 목록을 받기 전에 둘 골격 칸 수입니다. 네 줄을 채웁니다.
    private static let skeletonCount = 16
    private static let columnCount = 4

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.gutter) {
            Text(MyText.presetSheetTitle)
                .manyakTextStyle(theme.typography.titleLarge)
                .foregroundStyle(theme.colors.text)
                .accessibilityAddTraits(.isHeader)
            switch load {
            case .loading:
                ManyakSkeleton {
                    grid {
                        ForEach(0..<Self.skeletonCount, id: \.self) { _ in
                            ManyakSkeletonBlock(shape: Circle())
                                .aspectRatio(1, contentMode: .fit)
                        }
                    }
                }
            case .failed:
                VStack(spacing: theme.spacing.component) {
                    Text(MyText.presetLoadFailed)
                        .manyakTextStyle(theme.typography.bodyLargeStrong)
                        .foregroundStyle(theme.colors.text)
                        .multilineTextAlignment(.center)
                    ManyakButton(MyText.retry, role: .neutral, action: onRetry)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, theme.spacing.block)
            case .ready:
                ScrollView {
                    grid {
                        ForEach(presets) { preset in
                            PresetCell(
                                preset: preset,
                                isSelected: preset.imageURL != nil && preset.imageURL == selectedURL
                            ) {
                                onSelect(preset)
                            }
                        }
                    }
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.height
                    } action: {
                        gridHeight = $0
                    }
                }
                .frame(height: maxGridHeight > 0 ? min(gridHeight, maxGridHeight) : gridHeight)
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .manyakSheetContent()
    }

    private func grid<Cells: View>(@ViewBuilder cells: () -> Cells) -> some View {
        LazyVGrid(
            columns: Array(
                repeating: GridItem(.flexible(), spacing: theme.spacing.compact),
                count: Self.columnCount
            ),
            spacing: theme.spacing.compact
        ) {
            cells()
        }
        // 고른 칸의 바깥 테두리가 격자 끝에서 잘리지 않게 테두리 두께만큼 띄웁니다.
        .padding(theme.sizes.selectionBorderWidth)
    }
}

/// 원형 프리셋 칸입니다. 고른 칸은 바깥 2pt borderBrand 테두리이고 눌림 덮개를 두지 않습니다.
private struct PresetCell: View {
    @Environment(\.manyakTheme) private var theme

    let preset: ProfilePreset
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            GeometryReader { proxy in
                ProfileImageCircle(thumbnail: preset.thumbnail, url: preset.imageURL, side: proxy.size.width)
            }
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if isSelected {
                    Circle()
                        .inset(by: -theme.sizes.selectionBorderWidth / 2)
                        .stroke(theme.colors.borderBrand, lineWidth: theme.sizes.selectionBorderWidth)
                }
            }
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(preset.key)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
