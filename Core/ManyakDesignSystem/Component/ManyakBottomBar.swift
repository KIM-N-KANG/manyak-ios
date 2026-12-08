import SwiftUI

extension View {
    /// 화면 아래에 고정하는 주요 버튼 막대입니다.
    ///
    /// 시스템 하단 막대(`safeAreaBar`)라 본문이 버튼 뒤로 지나갑니다. 막대 바탕은 깔지 않고 아래 가장자리를 soft로 두어
    /// 헤더처럼 본문이 옅게 사라집니다. 안의 `ManyakButton`은 Liquid Glass 버튼(비활성은 다른 버튼과 같은 불투명 채움)이고 여백은 좌우 gutter, 위아래 compact입니다.
    ///
    /// - Parameter isPresented: 막대를 둘지입니다. 내용이 준비되기 전이나 키보드가 열린 동안 막대를 빼는 화면이 씁니다.
    public func manyakBottomBar<Bar: View>(isPresented: Bool = true, @ViewBuilder _ bar: () -> Bar) -> some View {
        let bar = bar()
        return
            safeAreaBar(edge: .bottom, spacing: 0) {
                if isPresented {
                    bar.manyakBottomBarContent()
                }
            }
            .scrollEdgeEffectStyle(.soft, for: .bottom)
    }

    /// 하단 고정 버튼처럼 본문 위에 떠 있는 자리의 `ManyakButton`을 Liquid Glass 버튼으로 그립니다.
    /// 주 동작과 파괴 동작은 색을 입힌 `glassProminent`, 중립은 `glass`입니다. 비활성은 재질과 상관없이 불투명 채움입니다.
    public func manyakGlassButtons() -> some View {
        environment(\.manyakButtonMaterial, .glass)
    }

    /// 하단 막대 안 내용의 여백과 버튼 재질입니다. 폼 스크롤 뷰처럼 막대를 직접 붙이는 공용 부품이 함께 씁니다.
    func manyakBottomBarContent() -> some View {
        modifier(BottomBarContent())
    }
}

/// `ManyakButton`의 재질입니다.
enum ManyakButtonMaterial {
    /// 시스템 채움 버튼(`borderedProminent`, `bordered`)
    case solid
    /// 시스템 유리 버튼(`glassProminent`, `glass`)
    case glass
}

extension EnvironmentValues {
    @Entry var manyakButtonMaterial: ManyakButtonMaterial = .solid
}

private struct BottomBarContent: ViewModifier {
    @Environment(\.manyakTheme) private var theme

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.vertical, theme.spacing.compact)
            .manyakGlassButtons()
    }
}
