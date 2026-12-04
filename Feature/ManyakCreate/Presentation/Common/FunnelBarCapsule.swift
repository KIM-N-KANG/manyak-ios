import ManyakDesignSystem
import SwiftUI

/// 제작 하단 막대에서 버튼 줄 위에 얹는 유리 캡슐입니다. 추가 정보의 스토리 완성 비용과 스토리라인의 선택한 키워드 보기가
/// 같은 높이(입력 최소 높이)와 같은 시스템 유리 모양을 씁니다. 막대의 유리 버튼과 함께 본문이 뒤로 비쳐 지나갑니다.
///
/// `action`이 있으면 누르면 반응하는 유리 버튼이고, 없으면 정보만 보이는 상자입니다. 접근성 글자 크기에서는 내용이 두 줄이
/// 되도록 위아래 여백을 더해 높이가 자랍니다.
struct FunnelBarCapsule<Content: View>: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let action: (() -> Void)?
    private let content: Content

    init(action: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.action = action
        self.content = content()
    }

    var body: some View {
        if let action {
            Button(action: action) {
                surface.contentShape(theme.shapes.pill)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: theme.shapes.pill)
            .manyakMinimumTouchTarget()
        } else {
            surface
                .glassEffect(.regular, in: theme.shapes.pill)
        }
    }

    private var surface: some View {
        content
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.vertical, dynamicTypeSize.isAccessibilitySize ? theme.spacing.compact : 0)
            .frame(minHeight: theme.sizes.input)
    }
}
