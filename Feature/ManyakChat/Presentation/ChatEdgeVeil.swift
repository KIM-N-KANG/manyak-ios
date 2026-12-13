import ManyakDesignSystem
import SwiftUI

/// 채팅방 헤더와 입력 영역 뒤 가장자리에 화면 바탕색을 덧깝니다.
///
/// 어두운 이미지가 막대 뒤를 지날 때 라이트 모드에서도 막대 둘레가 검게 보이지 않도록, 가장자리 효과 위에 화면 바탕색을
/// 덧깔아 뒤 내용과 상관없이 화면 모양의 톤을 지킵니다. 막대 높이만큼은 고르게 깔고 안쪽으로 `section`만큼 걸쳐 사라집니다.
struct ChatEdgeVeil: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        // 이 뷰의 틀은 헤더 아래 끝부터 하단 막대 위 끝까지이고, 안전 영역 값은 그 바깥에 놓인 막대와 키보드의 높이입니다.
        // 두 띠를 각자 틀 끝에 붙여 바깥으로 그만큼 내밉니다.
        GeometryReader { proxy in
            let fade = theme.spacing.section
            let top = proxy.safeAreaInsets.top
            let bottom = proxy.safeAreaInsets.bottom
            // 겹치기는 바탕의 크기를 바꾸지 않아, 키보드가 올라와 틀이 띠보다 낮아져도 아래 띠가 하단 막대 위 끝에서 사라집니다.
            Color.clear
                .overlay(alignment: .top) {
                    band(solidUntil: top / (top + fade), towards: .bottom)
                        .frame(height: top + fade)
                        .offset(y: -top)
                }
                .overlay(alignment: .bottom) {
                    band(solidUntil: bottom / (bottom + fade), towards: .top)
                        .frame(height: bottom + fade)
                        .offset(y: bottom)
                }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// 화면 끝에서 `solidUntil` 비율까지는 고르게 깔고 그 뒤 `towards` 쪽 끝에서 사라지는 띠입니다.
    private func band(solidUntil location: CGFloat, towards end: UnitPoint) -> some View {
        let veil = theme.colors.surface.opacity(theme.sizes.chatEdgeVeilOpacity)
        return LinearGradient(
            stops: [
                .init(color: veil, location: 0),
                .init(color: veil, location: location),
                .init(color: veil.opacity(0), location: 1),
            ],
            startPoint: end == .bottom ? .top : .bottom,
            endPoint: end
        )
    }
}
