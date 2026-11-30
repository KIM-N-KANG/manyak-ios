import SwiftUI

/// 마이 입력 화면의 스크롤 영역과 하단 고정 막대입니다.
///
/// 시스템은 누른 입력창의 커서 줄만 키보드 위로 올립니다. 이름표부터 안내 문구까지 칸 전체가 보이도록,
/// 입력창을 누를 때와 키보드가 올라와 보이는 높이가 줄어들 때 그 칸이 가려졌으면 보이는 영역 안으로 스크롤합니다.
/// 하단 버튼은 시스템 하단 막대(`safeAreaBar`)에 두어 키보드 위로 함께 올라가고 스크롤 가장자리 효과를 받습니다.
struct MyFormScrollView<Content: View, Bar: View>: View {
    /// 스크롤할 때마다 바뀌는 위치라 화면을 다시 그리지 않도록 관찰하지 않는 상자에 둡니다.
    @State private var layout = MyFormLayout()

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
            scroll.safeAreaBar(edge: .bottom) { bar }
        }
    }

    private func scrollArea(_ proxy: ScrollViewProxy) -> some View {
        ScrollView {
            content
        }
        .scrollDismissesKeyboard(.interactively)
        .onGeometryChange(for: MyFormLayout.Viewport.self) { geometry in
            // 하단 막대를 붙이기 전 스크롤 영역의 프레임이 내비게이션 바, 하단 막대, 키보드를 뺀 보이는 범위입니다.
            let frame = geometry.frame(in: .global)
            return MyFormLayout.Viewport(top: frame.minY, bottom: frame.maxY)
        } action: { viewport in
            let previous = layout.viewport
            layout.viewport = viewport
            // 보이는 영역이 줄 때(키보드가 올라올 때)만 따라갑니다. 끌어서 키보드를 내리는 동안에는
            // 영역이 늘기만 하므로 손가락의 스크롤과 다투지 않습니다.
            guard let previous, viewport.height < previous.height, let field = layout.focusedField else { return }
            reveal(field, with: proxy)
        }
        .environment(
            \.myFormScroller,
            MyFormScroller(
                focusChanged: { id, isFocused in
                    if isFocused {
                        layout.focusedField = id
                        reveal(id, with: proxy)
                    } else if layout.focusedField == id {
                        layout.focusedField = nil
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

    var viewport: Viewport?
    var fieldFrames: [AnyHashable: CGRect] = [:]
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
    let focusChanged: @MainActor (AnyHashable, Bool) -> Void
    let frameChanged: @MainActor (AnyHashable, CGRect) -> Void
    let reveal: @MainActor (AnyHashable) -> Void
}

extension EnvironmentValues {
    @Entry var myFormScroller: MyFormScroller?
}
