import SwiftUI

extension View {
    /// 헤더 바로 아래에 고정하는 줄(세그먼트, 단계 표시)입니다.
    ///
    /// 시스템 상단 막대(`safeAreaBar`)라 헤더와 줄이 한 막대가 됩니다. 막대를 받치는 동안에는 앱 전체의 soft 대신 시스템
    /// `hard` 가장자리 효과로 헤더와 줄 뒤를 균일하게 받치고 아래 끝에 옅은 구분선을 둡니다. 연락처 상세처럼 고정된 조작 요소
    /// 뒤의 글자가 읽히지 않게 하려는 것입니다. 받치지 않는 동안에는 바탕도 구분선도 없이 화면 바탕과 이어집니다.
    ///
    /// 스크롤 영역 하나나 그것을 담은 뷰에 붙입니다. 스크롤 영역 여럿을 바꿔 보여 주는 화면은 각 스크롤 영역에
    /// `manyakTopBarScrollEdge()`를 함께 붙이고, 그러면 막대는 받침을 정하지 않고 각 스크롤 영역에 맡깁니다.
    /// 줄이 비면 막대 높이도 0이고 헤더만 받칩니다.
    ///
    /// - Parameter isBacked: 막대를 받칠지입니다. `nil`이면 내용이 막대 뒤로 들어가 있는 동안 받칩니다. 줄이 처음에는
    ///   내용 안에 있다가 막대로 옮겨 붙는 화면은 붙은 동안만 `true`를 넘기고, 그 전에는 다른 화면 헤더처럼 soft로 옅어집니다.
    public func manyakTopBar(isBacked: Bool? = nil, @ViewBuilder _ bar: () -> some View) -> some View {
        modifier(TopBarScrollEdge(isBacked: isBacked, isScrollArea: false))
            .safeAreaBar(edge: .top, spacing: 0) {
                VStack(spacing: 0, content: bar)
                    // 줄의 여백도 누름을 받아, 막대 뒤로 들어간 행이 여백 사이로 눌리지 않게 합니다.
                    .background {
                        Rectangle()
                            .fill(.clear)
                            .contentShape(Rectangle())
                            .accessibilityHidden(true)
                    }
            }
    }

    /// 이 스크롤 영역의 위쪽 가장자리 효과를 내용이 막대 뒤로 들어가 있을 때만 보입니다.
    ///
    /// 시스템 `hard` 효과는 내용이 화면보다 짧으면 맨 위에서도 바탕과 구분선을 그려, 시스템 내비게이션 바처럼 맨 위에서는
    /// 투명하도록 직접 숨깁니다. 스크롤 영역을 바꿔 보여 주는 화면에서는 영역마다 붙여 각자의 스크롤 위치를 따르게 합니다.
    public func manyakTopBarScrollEdge() -> some View {
        modifier(TopBarScrollEdge(isBacked: nil, isScrollArea: true))
            .preference(key: ScrollAreasOwnEdge.self, value: true)
    }
}

/// 안쪽 스크롤 영역이 받침을 스스로 정하는지입니다.
///
/// 막대를 붙인 뷰에서 읽는 스크롤 위치는 그 안의 스크롤 영역 하나만 따라가고, 나중에 나타난 영역으로 옮겨 가지 않습니다.
/// 그 위치로 가장자리 효과를 숨기면 안쪽 영역이 내용이 막대 뒤에 있다고 정해도 숨김이 이겨 받침이 나오지 않습니다.
private struct ScrollAreasOwnEdge: PreferenceKey {
    static let defaultValue = false

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

private struct TopBarScrollEdge: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    /// `nil`이면 스크롤 위치로 정합니다.
    let isBacked: Bool?
    /// 스크롤 영역마다 붙인 것인지입니다. 막대에 붙인 것은 안쪽 영역이 받침을 정하면 물러납니다.
    let isScrollArea: Bool
    @State private var isContentUnderBar = false
    @State private var isShown = false
    @State private var scrollAreasOwnEdge = false

    func body(content: Content) -> some View {
        let decides = isScrollArea || !scrollAreasOwnEdge
        content
            .onPreferenceChange(ScrollAreasOwnEdge.self) { owned in
                if !isScrollArea { scrollAreasOwnEdge = owned }
            }
            .onScrollGeometryChange(for: Bool.self) {
                // 맨 위에서는 위치가 위 안쪽 여백(헤더와 막대 높이)만큼 음수입니다. 그보다 내려가면 내용이 막대 뒤에 있습니다.
                $0.contentOffset.y + $0.contentInsets.top > 0
            } action: { _, isUnder in
                isContentUnderBar = isUnder
                update()
            }
            .onChange(of: isBacked, initial: true) { update() }
            .scrollEdgeEffectStyle(decides ? (isBacked == nil || isShown ? .hard : .soft) : nil, for: .top)
            .scrollEdgeEffectHidden(decides && isBacked == nil && !isShown, for: .top)
    }

    /// 받침이 바뀌는 순간 뚝 켜지지 않게 짧게 페이드합니다.
    private func update() {
        let target = isBacked ?? isContentUnderBar
        guard target != isShown else { return }
        let millis = target ? theme.motion.elementEnterMillis : theme.motion.elementExitMillis
        withAnimation(.easeInOut(duration: Double(millis) / 1000)) {
            isShown = target
        }
    }
}
