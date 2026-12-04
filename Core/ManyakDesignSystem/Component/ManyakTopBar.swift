import SwiftUI

extension View {
    /// 헤더 바로 아래에 고정하는 줄(세그먼트, 단계 표시)입니다.
    ///
    /// 시스템 상단 막대(`safeAreaBar`)라 스크롤한 내용이 헤더 뒤에서 옅게 사라집니다. 줄이 차지하는 띠는 화면 바탕(`surface`)으로
    /// 가려 반투명 세그먼트 뒤로 글자가 비치지 않게 하고, 띠의 위아래 끝만 투명하게 풀어 헤더의 페이드와 아래 내용에 이어지게 합니다.
    /// 스크롤 영역이나 그것을 담은 뷰에 붙이고, 바탕이 `surface`인 화면에서 씁니다. 줄이 비면 막대 높이도 0이고 가림도 없습니다.
    public func manyakTopBar(@ViewBuilder _ bar: () -> some View) -> some View {
        safeAreaBar(edge: .top, spacing: 0) {
            VStack(spacing: 0, content: bar)
                .background { TopBarBacking() }
        }
    }
}

/// 줄 뒤를 가리는 바탕입니다. 쉬는 상태에서는 줄 뒤에 내용이 없어 화면 바탕과 구별되지 않습니다.
/// 누름을 받아 가려진 행이 줄의 빈 곳으로 눌리지 않게 합니다.
///
/// 시스템 `hard` 가장자리 효과는 띠 아래에 경계선과 잘린 글자를 남기고, 띠 아래로 번지는 바탕은 맨 위에서도 첫 행을 흐리게 해
/// 띠 안에서만 칠합니다. 위아래 투명한 부분은 띠가 낮으면 함께 줄어 높이가 0인 줄에는 아무것도 그리지 않습니다.
private struct TopBarBacking: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        let surface = theme.colors.surface
        VStack(spacing: 0) {
            LinearGradient(colors: [surface.opacity(0), surface], startPoint: .top, endPoint: .bottom)
                .frame(maxHeight: theme.sizes.topBarFadeIn)
            surface
            LinearGradient(colors: [surface, surface.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(maxHeight: theme.sizes.topBarFadeOut)
        }
        .accessibilityHidden(true)
    }
}
