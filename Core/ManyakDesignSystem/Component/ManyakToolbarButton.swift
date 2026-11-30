import SwiftUI

/// 시스템 내비게이션 바와 툴바에 두는 아이콘 버튼입니다. `ToolbarItem` 안에만 둡니다.
///
/// 틀, 여백과 눌림 덮개를 두지 않습니다. 바탕(Liquid Glass), 44pt 터치 영역, 이웃 항목과의 간격과 눌림 반응은 시스템이
/// 줍니다. 콘텐츠 안 아이콘 버튼은 `ManyakIconButton`을 씁니다.
public struct ManyakToolbarButton: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    private let icon: ManyakIcon
    private let accessibilityName: String
    private let showsUnreadDot: Bool
    private let action: () -> Void

    /// - Parameters:
    ///   - accessibilityName: VoiceOver가 읽는 이름입니다. 문구는 쓰는 도메인이 정합니다.
    ///   - showsUnreadDot: 아이콘 오른쪽 위에 안 읽음 점을 둡니다. 점의 뜻은 이름 문구로 함께 전합니다.
    public init(
        _ icon: ManyakIcon,
        accessibilityName: String,
        showsUnreadDot: Bool = false,
        action: @escaping () -> Void
    ) {
        self.icon = icon
        self.accessibilityName = accessibilityName
        self.showsUnreadDot = showsUnreadDot
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(icon)
                .resizable()
                .frame(width: theme.sizes.toolbarIcon, height: theme.sizes.toolbarIcon)
                .foregroundStyle(isEnabled ? theme.colors.text : theme.colors.textDisabled)
                .overlay(alignment: .topTrailing) {
                    if showsUnreadDot {
                        Circle()
                            .fill(theme.colors.backgroundDangerBold)
                            .frame(width: theme.sizes.unreadDot, height: theme.sizes.unreadDot)
                            .accessibilityHidden(true)
                    }
                }
        }
        .accessibilityLabel(accessibilityName)
    }
}
