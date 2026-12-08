import SwiftUI

/// 폼 화면의 스크롤 영역과 하단 고정 막대입니다.
///
/// 시스템은 누른 입력창의 커서 줄만 키보드 위로 올립니다. 이름표부터 안내 문구까지 칸 전체와 위아래 여백이 보이도록,
/// 입력창을 누를 때와 키보드가 올라와 보이는 높이가 줄어들 때 그 칸이 가려졌으면 보이는 영역 안으로 스크롤합니다.
/// 여백이 있어 칸이 키보드나 내비게이션 바에 딱 붙지 않습니다.
///
/// 하단 버튼은 `manyakBottomBar`와 같은 시스템 하단 막대(`safeAreaBar`)의 유리 버튼이고 여백도 같습니다. 쓰는 쪽은
/// 버튼만 넘기고 여백을 따로 두지 않습니다. 버튼은 키보드를 따라 올라오지 않고
/// 화면 맨 아래 제자리에서 키보드에 가려집니다(Android와 같음). 대신 키보드가 가린 만큼 스크롤 끝에 여백을 더해
/// 버튼이 차지하던 높이까지 내용이 키보드 바로 위로 올라올 수 있게 합니다.
public struct ManyakFormScrollView<Content: View, Bar: View>: View {
    @Environment(\.manyakTheme) private var theme
    /// 스크롤할 때마다 바뀌는 위치라 화면을 다시 그리지 않도록 관찰하지 않는 상자에 둡니다.
    @State private var layout = ManyakFormLayout()
    /// 하단 막대 위 끝보다 키보드가 더 올라온 높이입니다. 그만큼 스크롤 끝에 여백을 둡니다.
    @State private var keyboardOverlap: CGFloat = 0
    /// 칸 위치와 보이는 범위로 계산한 위치로 스크롤합니다. 기준점(`scrollTo(id:anchor:)`)으로는 칸 밖 여백을 맞출 수 없습니다.
    @State private var position = ScrollPosition()

    private let content: Content
    private let bar: Bar

    public init(@ViewBuilder content: () -> Content, @ViewBuilder bar: () -> Bar) {
        self.content = content()
        self.bar = bar()
    }

    public var body: some View {
        scrollView
    }

    @ViewBuilder private var scrollView: some View {
        let scroll = scrollArea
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
                        Task { @MainActor in revealFocusedFieldIfHidden() }
                    }
                scroll
                    .contentMargins(.bottom, keyboardOverlap, for: .scrollContent)
                    .safeAreaBar(edge: .bottom, spacing: 0) {
                        // 키보드에 가린 버튼이 반투명 키보드 너머로 비치지 않게 숨깁니다. 자리는 그대로 둡니다.
                        bar
                            .manyakBottomBarContent()
                            .opacity(keyboardOverlap > 0 ? 0 : 1)
                            .accessibilityHidden(keyboardOverlap > 0)
                            .animation(
                                .easeOut(duration: Double(theme.motion.elementExitMillis) / 1000),
                                value: keyboardOverlap > 0
                            )
                    }
                    .scrollEdgeEffectStyle(.soft, for: .bottom)
                    .ignoresSafeArea(.keyboard, edges: .bottom)
            }
        }
    }

    private var scrollArea: some View {
        ScrollView {
            content
        }
        .scrollPosition($position)
        .onScrollGeometryChange(for: ManyakFormLayout.ScrollRange.self) { geometry in
            // `scrollTo(y:)`는 내용 맨 위가 0이고 `contentOffset`은 위 안쪽 여백(내비게이션 바)만큼 음수에서 시작합니다.
            let insets = geometry.contentInsets.top + geometry.contentInsets.bottom
            return ManyakFormLayout.ScrollRange(
                offset: geometry.contentOffset.y + geometry.contentInsets.top,
                maxOffset: max(0, geometry.contentSize.height + insets - geometry.containerSize.height)
            )
        } action: { _, range in
            layout.scrollRange = range
        }
        .scrollDismissesKeyboard(.interactively)
        // 키보드를 내리는 버튼을 따로 두지 않으므로 내용이 짧아도 언제나 끌어서 키보드를 내릴 수 있게 합니다.
        .scrollBounceBehavior(.always, axes: .vertical)
        .onGeometryChange(for: ManyakFormLayout.Viewport.self) { geometry in
            // 하단 막대를 붙이기 전 스크롤 영역의 프레임이 내비게이션 바와 하단 막대를 뺀 범위입니다.
            // 막대가 없는 화면은 키보드도 빠져 있습니다.
            let frame = geometry.frame(in: .global)
            return ManyakFormLayout.Viewport(top: frame.minY, bottom: frame.maxY)
        } action: { frame in
            layout.scrollFrame = frame
            revealFocusedFieldIfHidden()
        }
        .environment(
            \.manyakFormScroller,
            ManyakFormScroller(
                focusChanged: { id, isFocused in
                    if isFocused {
                        layout.focusedField = id
                        reveal(id)
                    } else if layout.focusedField == id {
                        layout.focusedField = nil
                    }
                },
                frameChanged: { id, frame in
                    let previous = layout.fieldFrames[id]
                    layout.fieldFrames[id] = frame
                    if layout.pendingReveal == id {
                        layout.pendingReveal = nil
                        // 새 항목으로 늘어난 스크롤 범위가 반영된 다음 차례에 옮깁니다.
                        Task { @MainActor in reveal(id) }
                    }
                    // 입력으로 줄이 늘어 칸이 커지면 늘어난 위치로 다시 판정합니다. 시스템은 늘어난 칸을 따라가지 않습니다.
                    // 스크롤 중 화면 좌표의 소수점 오차로 높이가 미세하게 달라지는 것은 늘어난 것으로 보지 않습니다.
                    guard id == layout.focusedField, let previous, frame.height > previous.height + 0.5 else { return }
                    reveal(id, whileTyping: true)
                },
                reveal: { reveal($0, whileTyping: true) },
                revealWhenPlaced: { id in
                    if layout.fieldFrames[id] != nil {
                        Task { @MainActor in reveal(id) }
                    } else {
                        layout.pendingReveal = id
                    }
                }
            )
        )
    }

    /// 보이는 영역이 줄 때(키보드가 올라올 때)만 따라갑니다. 끌어서 키보드를 내리는 동안에는 영역이 늘기만 하므로
    /// 손가락의 스크롤과 다투지 않습니다.
    private func revealFocusedFieldIfHidden() {
        let viewport = layout.viewport
        defer { layout.lastViewport = viewport }
        guard let viewport, let previous = layout.lastViewport, viewport.height < previous.height,
            let field = layout.focusedField
        else { return }
        reveal(field)
    }

    private func reveal(_ id: AnyHashable, whileTyping: Bool = false) {
        let margin = theme.spacing.inputReveal
        guard let target = layout.offsetToReveal(id, whileTyping: whileTyping, margin: margin) else { return }
        withAnimation { position.scrollTo(y: target) }
    }
}

extension ManyakFormScrollView where Bar == EmptyView {
    public init(@ViewBuilder content: () -> Content) {
        self.init(content: content, bar: { EmptyView() })
    }
}

/// 스크롤 영역에서 보이는 범위와 입력 칸의 위치입니다. 둘 다 화면 좌표입니다.
final class ManyakFormLayout {
    struct Viewport: Equatable {
        let top: CGFloat
        let bottom: CGFloat
        var height: CGFloat { bottom - top }
    }

    /// 스크롤 영역에서 내비게이션 바와 하단 막대를 뺀 범위입니다.
    var scrollFrame: Viewport?
    /// 키보드 위 끝입니다. 키보드가 없으면 하단 안전 영역의 위 끝입니다. 막대가 없는 화면은 재지 않습니다.
    var keyboardTop: CGFloat?
    var lastViewport: Viewport?
    var fieldFrames: [AnyHashable: CGRect] = [:]
    /// 더한 뒤 아직 자리를 잡지 않은 항목입니다. 위치를 알리면 보이게 합니다.
    var pendingReveal: AnyHashable?

    /// 칸이 보일 수 있는 범위입니다. 하단 막대와 키보드 중 더 위에 있는 쪽까지입니다.
    var viewport: Viewport? {
        guard let scrollFrame else { return nil }
        guard let keyboardTop else { return scrollFrame }
        return Viewport(top: scrollFrame.top, bottom: min(scrollFrame.bottom, keyboardTop))
    }

    /// 키보드가 하단 막대 위 끝보다 더 올라온 높이입니다.
    var keyboardOverlap: CGFloat {
        guard let scrollFrame, let keyboardTop else { return 0 }
        return max(0, scrollFrame.bottom - keyboardTop)
    }
    var focusedField: AnyHashable?
    /// 스크롤 영역의 지금 세로 위치와 끝까지 내렸을 때의 위치입니다. 내용 맨 위가 보이면 0입니다.
    struct ScrollRange: Equatable {
        var offset: CGFloat = 0
        var maxOffset: CGFloat = .greatestFiniteMagnitude
    }
    var scrollRange = ScrollRange()

    /// 칸과 위아래 `margin`이 보이는 범위를 벗어났으면 스크롤할 세로 위치를 돌려줍니다. 이미 보이면 스크롤하지 않습니다.
    /// 아래로 가렸으면 칸 아래 끝을, 위로 가렸으면 위 끝을 보이는 범위 끝에 맞춥니다. 칸이 보이는 범위보다 크면
    /// (큰 글자의 여러 줄 입력) 누를 때는 커서가 있는 위쪽을, 입력하거나 아래 오류를 알릴 때는 아래쪽을 맞춥니다.
    func offsetToReveal(_ id: AnyHashable, whileTyping: Bool, margin: CGFloat) -> CGFloat? {
        guard let viewport, let field = fieldFrames[id] else { return nil }
        let frame = field.insetBy(dx: 0, dy: -margin)
        let distance: CGFloat
        if frame.height > viewport.height {
            distance = whileTyping ? frame.maxY - viewport.bottom : frame.minY - viewport.top
        } else if frame.maxY > viewport.bottom {
            distance = frame.maxY - viewport.bottom
        } else if frame.minY < viewport.top {
            distance = frame.minY - viewport.top
        } else {
            return nil
        }
        // 내용 끝을 넘겨 스크롤하면 내비게이션 바 아래나 내용 끝에 빈 띠가 남으므로 스크롤할 수 있는 범위 안에 둡니다.
        return min(max(scrollRange.offset + distance, 0), scrollRange.maxOffset)
    }
}

/// 입력창이 자기 칸의 위치를 알리고 그 칸을 보이게 해 달라고 스크롤 영역에 알리는 통로입니다.
struct ManyakFormScroller {
    let focusChanged: @MainActor (AnyHashable, Bool) -> Void
    let frameChanged: @MainActor (AnyHashable, CGRect) -> Void
    let reveal: @MainActor (AnyHashable) -> Void
    /// 막 더한 항목입니다. 자리를 잡으면 가린 경우에만 보이게 합니다.
    let revealWhenPlaced: @MainActor (AnyHashable) -> Void
}

extension View {
    /// 폼 스크롤 뷰 안 목록의 한 항목입니다. 목록이 `manyakFormRevealsAddedItem(_:)`으로 이 항목을 더했다고 알리면
    /// 이 항목이 보이게 스크롤합니다.
    public func manyakFormRevealTarget(_ id: some Hashable) -> some View {
        modifier(FormRevealTarget(key: FormRevealKey(id: AnyHashable(id))))
    }

    /// 목록 끝에 항목이 더해지면 그 항목(`manyakFormRevealTarget`)이 보이게 합니다. 항목과 위아래 여백이 이미 다 보이면
    /// 스크롤하지 않고, 가렸으면 보이는 데 필요한 만큼만 옮깁니다. 키보드가 가린 것도 가린 것으로 봅니다. 항목이 보이는 범위보다
    /// 크면 위 끝을 맞춥니다. 탭을 바꾸는 것처럼 목록이 통째로 바뀐 것은 더한 것으로 보지 않습니다.
    public func manyakFormRevealsAddedItem<ID: Hashable>(_ ids: [ID]) -> some View {
        modifier(FormRevealsAdded(ids: ids))
    }

    /// `ManyakFormTextField`가 아닌 시스템 `TextField`를 폼 스크롤 뷰에 둘 때 붙입니다. 칸의 위치와 초점을 알려
    /// 초점을 받거나 키보드가 올라와 칸이 가리면 보이게 스크롤합니다. 폼 스크롤 뷰는 키보드 안전 영역을 무시하므로
    /// 이것이 없으면 키보드가 칸을 가립니다.
    public func manyakFormFocusTarget(_ id: some Hashable, isFocused: Bool) -> some View {
        modifier(FormFocusTarget(key: FormRevealKey(id: AnyHashable(id)), isFocused: isFocused))
    }
}

private struct FormFocusTarget: ViewModifier {
    @Environment(\.manyakFormScroller) private var scroller
    let key: FormRevealKey
    let isFocused: Bool

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .global)
            } action: { frame in
                scroller?.frameChanged(key, frame)
            }
            .onChange(of: isFocused) { _, focused in scroller?.focusChanged(key, focused) }
    }
}

private struct FormRevealKey: Hashable {
    let id: AnyHashable
}

private struct FormRevealTarget: ViewModifier {
    @Environment(\.manyakFormScroller) private var scroller
    let key: FormRevealKey

    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self) {
            $0.frame(in: .global)
        } action: { frame in
            scroller?.frameChanged(key, frame)
        }
    }
}

private struct FormRevealsAdded<ID: Hashable>: ViewModifier {
    @Environment(\.manyakFormScroller) private var scroller
    let ids: [ID]

    func body(content: Content) -> some View {
        content.onChange(of: ids) { old, new in
            // 빈 목록이 한 번에 여럿으로 채워진 것은 불러온 것이라 더한 것으로 보지 않습니다.
            guard new.count > old.count, !old.isEmpty || new.count == 1, Array(new.prefix(old.count)) == old,
                let added = new.last
            else { return }
            scroller?.revealWhenPlaced(FormRevealKey(id: AnyHashable(added)))
        }
    }
}

extension EnvironmentValues {
    @Entry var manyakFormScroller: ManyakFormScroller?
}
