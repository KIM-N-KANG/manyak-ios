import ManyakDesignSystem
import ManyakNavigation
import SwiftUI

extension View {
    /// 탭 루트의 시스템 내비게이션 바입니다. 큰 제목 없이 왼쪽에 홈은 로고, 나머지 탭은 탭 이름을 둡니다.
    /// 오른쪽 버튼은 각 기능 화면이 자기 툴바에 더합니다.
    func tabRootHeader(_ tab: MainTab) -> some View {
        modifier(TabRootHeader(tab: tab))
    }
}

private struct TabRootHeader: ViewModifier {
    @Environment(\.manyakTheme) private var theme

    let tab: MainTab

    func body(content: Content) -> some View {
        content
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    // 막대 항목은 폭을 좁게 제안해 로고가 줄어들고 큰 글자에서 제목이 말줄임됩니다. 원래 크기를 그대로 씁니다.
                    leading.fixedSize()
                }
                // 로고와 제목은 버튼이 아니라 시스템이 조작 요소에 두르는 바탕을 두지 않습니다.
                .sharedBackgroundVisibility(.hidden)
            }
    }

    @ViewBuilder
    private var leading: some View {
        if tab == .home {
            Image(ManyakIcon.logoManyak)
                .resizable()
                .scaledToFit()
                .frame(height: theme.sizes.logo)
                .accessibilityElement()
                .accessibilityLabel(Text("app_logo_description"))
                .accessibilityAddTraits([.isImage, .isHeader])
        } else {
            Text(tab.title)
                .manyakTextStyle(theme.typography.titleLarge)
                .foregroundStyle(theme.colors.text)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
        }
    }
}
