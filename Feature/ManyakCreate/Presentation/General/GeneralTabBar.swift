import ManyakDesignSystem
import SwiftUI

/// 일반 제작의 일곱 탭입니다. 한 줄 가로 스크롤 안의 시스템 세그먼트 컨트롤이고 필수 탭은 이름 뒤에 ` *`를 붙입니다.
/// 오류가 있는 탭은 이름을 위험색으로 그리고, 고른 탭이 바뀌면 그 칸이 보이게 스크롤합니다.
struct GeneralTabBar: View {
    @Environment(\.manyakTheme) private var theme
    let selected: GeneralTab
    let errorTabs: Set<GeneralTab>
    let isEnabled: Bool
    let onSelect: (GeneralTab) -> Void

    var body: some View {
        let tabs = GeneralTab.allCases
        ManyakSegmentedControl(
            tabs.map {
                ManyakSegment(
                    GeneralText.tab($0) + ($0.hasRequiredField ? " *" : ""),
                    hasError: errorTabs.contains($0)
                )
            },
            selectedIndex: selected.rawValue,
            horizontalInset: theme.spacing.gutter
        ) { onSelect(tabs[$0]) }
        .disabled(!isEnabled)
        .padding(.vertical, theme.spacing.compact)
        .background(theme.colors.surface)
    }
}
