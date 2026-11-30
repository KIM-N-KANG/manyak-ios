import ManyakDesignSystem
import SwiftUI

/// 마이 입력 화면의 스크롤 영역과 하단 고정 막대입니다.
///
/// 시스템은 누른 입력창의 커서 줄만 키보드 위로 올립니다. 이름표부터 안내 문구까지 칸 전체가 보이도록,
/// 입력창을 누를 때와 키보드가 올라와 보이는 높이가 줄어들 때 그 칸이 가려졌으면 보이는 영역 안으로 스크롤합니다.
///
/// 하단 버튼은 시스템 하단 막대(`safeAreaBar`)에 두어 스크롤 가장자리 효과를 받되 키보드를 따라 올라오지 않고
/// 화면 맨 아래 제자리에서 키보드에 가려집니다(Android와 같음). 대신 키보드가 가린 만큼 스크롤 끝에 여백을 더해
/// 버튼이 차지하던 높이까지 내용이 키보드 바로 위로 올라올 수 있게 합니다.
struct MyFormScrollView<Content: View, Bar: View>: View {
    @Environment(\.manyakTheme) private var theme
    /// 스크롤할 때마다 바뀌는 위치라 화면을 다시 그리지 않도록 관찰하지 않는 상자에 둡니다.
    @State private var layout = MyFormLayout()
    /// 하단 막대 위 끝보다 키보드가 더 올라온 높이입니다. 그만큼 스크롤 끝에 여백을 둡니다.
    @State private var keyboardOverlap: CGFloat = 0

    private let content: Content
    private let bar: Bar

    init(@ViewBuilder content: () -> Content, @ViewBuilder bar: () -> Bar) {
        self.content = content()
        self.bar = bar()
    }

    var body: some View {
        ScrollViewReader { proxy in
            scrollView(proxy)
        }
    }

    @ViewBuilder private func scrollView(_ proxy: ScrollViewProxy) -> some View {
        let scroll = scrollArea(proxy)
        // 막대가 없는 화면에 빈 막대를 붙이면 시스템이 입력창을 누를 때 칸을 지나치게 올리므로 붙이지 않습니다.
        if Bar.self == EmptyView.self {
            scroll
        } else {
            ZStack {
                // 키보드를 피하는 빈 판의 아래 끝이 키보드 위 끝입니다. 스크롤 영역은 키보드를 무시하므로 따로 잽니다.
                Color.clear
                    .onGeometryChange(for: CGFloat.self) {
                        $0.frame(in: .global).maxY
                    } action: { keyboardTop in
                        layout.keyboardTop = keyboardTop
                        keyboardOverlap = layout.keyboardOverlap
                        // 여백이 반영된 다음 차례에 스크롤해야 맨 아래 칸까지 키보드 위로 올릴 수 있습니다.
                        Task { @MainActor in revealFocusedFieldIfHidden(with: proxy) }
                    }
                scroll
                    .contentMargins(.bottom, keyboardOverlap, for: .scrollContent)
                    .safeAreaBar(edge: .bottom) {
                        // 키보드에 가린 버튼이 반투명 키보드 너머로 비치지 않게 숨깁니다. 자리는 그대로 둡니다.
                        bar
                            .opacity(keyboardOverlap > 0 ? 0 : 1)
                            .accessibilityHidden(keyboardOverlap > 0)
                            .animation(
                                .easeOut(duration: Double(theme.motion.elementExitMillis) / 1000),
                                value: keyboardOverlap > 0
                            )
                    }
                    .ignoresSafeArea(.keyboard, edges: .bottom)
            }
        }
    }

    private func scrollArea(_ proxy: ScrollViewProxy) -> some View {
        ScrollView {
            content
        }
        .scrollDismissesKeyboard(.interactively)
        .onGeometryChange(for: MyFormLayout.Viewport.self) { geometry in
            // 하단 막대를 붙이기 전 스크롤 영역의 프레임이 내비게이션 바와 하단 막대를 뺀 범위입니다.
            // 막대가 없는 화면은 키보드도 빠져 있습니다.
            let frame = geometry.frame(in: .global)
            return MyFormLayout.Viewport(top: frame.minY, bottom: frame.maxY)
        } action: { frame in
            layout.scrollFrame = frame
            revealFocusedFieldIfHidden(with: proxy)
        }
        .environment(
            \.myFormScroller,
            MyFormScroller(
                focusChanged: { id, isFocused, keyboardBarHeight in
                    if isFocused {
                        layout.focusedField = id
                        layout.keyboardBarHeight = keyboardBarHeight
                        // 키보드 위 막대가 생기거나 없어지면 스크롤 끝 여백이 바뀌므로 내용이 튀지 않게 함께 움직이고,
                        // 바뀐 여백이 반영된 다음 차례에 스크롤해야 맨 아래 칸까지 막대 위로 올릴 수 있습니다.
                        withAnimation { keyboardOverlap = layout.keyboardOverlap }
                        Task { @MainActor in reveal(id, with: proxy) }
                    } else if layout.focusedField == id {
                        layout.focusedField = nil
                        layout.keyboardBarHeight = 0
                        withAnimation { keyboardOverlap = layout.keyboardOverlap }
                    }
                },
                frameChanged: { id, frame in
                    let previous = layout.fieldFrames[id]
                    layout.fieldFrames[id] = frame
                    // 입력으로 줄이 늘어 칸이 커지면 늘어난 위치로 다시 판정합니다. 시스템은 늘어난 칸을 따라가지 않습니다.
                    guard id == layout.focusedField, let previous, frame.height > previous.height else { return }
                    reveal(id, with: proxy, whileTyping: true)
                },
                reveal: { reveal($0, with: proxy, whileTyping: true) }
            )
        )
    }

    /// 보이는 영역이 줄 때(키보드가 올라올 때)만 따라갑니다. 끌어서 키보드를 내리는 동안에는 영역이 늘기만 하므로
    /// 손가락의 스크롤과 다투지 않습니다.
    private func revealFocusedFieldIfHidden(with proxy: ScrollViewProxy) {
        let viewport = layout.viewport
        defer { layout.lastViewport = viewport }
        guard let viewport, let previous = layout.lastViewport, viewport.height < previous.height,
            let field = layout.focusedField
        else { return }
        reveal(field, with: proxy)
    }

    private func reveal(_ id: AnyHashable, with proxy: ScrollViewProxy, whileTyping: Bool = false) {
        guard let anchor = layout.anchorToReveal(id, whileTyping: whileTyping) else { return }
        withAnimation { proxy.scrollTo(id, anchor: anchor) }
    }
}

extension MyFormScrollView where Bar == EmptyView {
    init(@ViewBuilder content: () -> Content) {
        self.init(content: content, bar: { EmptyView() })
    }
}

/// 스크롤 영역에서 보이는 범위와 입력 칸의 위치입니다. 둘 다 화면 좌표입니다.
final class MyFormLayout {
    struct Viewport: Equatable {
        let top: CGFloat
        let bottom: CGFloat
        var height: CGFloat { bottom - top }
    }

    /// 스크롤 영역에서 내비게이션 바와 하단 막대를 뺀 범위입니다.
    var scrollFrame: Viewport?
    /// 키보드 위 끝입니다. 키보드가 없으면 하단 안전 영역의 위 끝입니다. 막대가 없는 화면은 재지 않습니다.
    var keyboardTop: CGFloat?
    /// 누른 칸이 키보드 위 막대(완료 버튼)를 띄우면 그 높이입니다. 막대는 키보드 높이에 들지 않습니다.
    var keyboardBarHeight: CGFloat = 0
    var lastViewport: Viewport?
    var fieldFrames: [AnyHashable: CGRect] = [:]

    /// 칸이 보일 수 있는 범위입니다. 하단 막대와 키보드(위 막대 포함) 중 더 위에 있는 쪽까지입니다.
    var viewport: Viewport? {
        guard let scrollFrame else { return nil }
        guard let keyboardTop else { return scrollFrame }
        return Viewport(top: scrollFrame.top, bottom: min(scrollFrame.bottom, keyboardTop - keyboardBarHeight))
    }

    /// 키보드(위 막대 포함)가 하단 막대 위 끝보다 더 올라온 높이입니다.
    var keyboardOverlap: CGFloat {
        guard let scrollFrame, let keyboardTop else { return 0 }
        return max(0, scrollFrame.bottom - (keyboardTop - keyboardBarHeight))
    }
    var focusedField: AnyHashable?

    /// 칸이 보이는 범위를 벗어났으면 맞출 기준점을 돌려줍니다. 이미 보이면 스크롤하지 않습니다.
    /// 칸이 보이는 범위보다 크면(큰 글자의 여러 줄 입력) 누를 때는 커서가 있는 위쪽을, 입력하거나 아래 오류를
    /// 알릴 때는 아래쪽을 맞춥니다.
    func anchorToReveal(_ id: AnyHashable, whileTyping: Bool) -> UnitPoint? {
        guard let viewport, let frame = fieldFrames[id] else { return nil }
        if frame.height > viewport.height { return whileTyping ? .bottom : .top }
        if frame.maxY > viewport.bottom { return .bottom }
        if frame.minY < viewport.top { return .top }
        return nil
    }
}

/// 입력창이 자기 칸의 위치를 알리고 그 칸을 보이게 해 달라고 스크롤 영역에 알리는 통로입니다.
struct MyFormScroller {
    /// 칸, 포커스 여부, 그 칸이 띄우는 키보드 위 막대의 높이입니다.
    let focusChanged: @MainActor (AnyHashable, Bool, CGFloat) -> Void
    let frameChanged: @MainActor (AnyHashable, CGRect) -> Void
    let reveal: @MainActor (AnyHashable) -> Void
}

extension EnvironmentValues {
    @Entry var myFormScroller: MyFormScroller?
}
