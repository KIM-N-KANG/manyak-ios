import SwiftUI

/// 하나 고르기 드롭다운의 선택지 하나입니다.
public struct ManyakChoice<Value: Hashable>: Identifiable {
    public let value: Value
    public let label: String

    public var id: Value { value }

    public init(_ value: Value, label: String) {
        self.value = value
        self.label = label
    }
}

/// 드롭다운의 선택지 아래에 구분선을 두고 붙이는 동작 행입니다(예: 페르소나 생성하기). 고른 값을 바꾸지 않습니다.
public struct ManyakChoiceAction {
    public let label: String
    public let icon: ManyakIcon
    public let action: () -> Void

    public init(_ label: String, icon: ManyakIcon, action: @escaping () -> Void) {
        self.label = label
        self.icon = icon
        self.action = action
    }
}

extension View {
    /// 값 하나를 고르는 드롭다운입니다. 이 뷰(고르는 칸)를 가리지 않고 바로 아래에 선택지 판을 내리며, 아래 공간이
    /// 모자라고 위가 더 넓으면 바로 위에 올립니다. 판의 폭은 칸 폭과 가장 긴 선택지 중 넓은 쪽입니다. 지금 값의 행은 backgroundSelected 바탕과 끝의 체크입니다.
    ///
    /// 판이 떠 있는 동안 바깥을 누르면 닫히고 뒤 화면은 스크롤되지 않습니다. 선택지를 누르면 바로 `onSelect`를 부르고
    /// 닫습니다. `action` 행은 판이 다 닫힌 뒤 불러 다음 화면이나 시트와 겹치지 않습니다.
    ///
    /// - Parameters:
    ///   - isPresented: 칸을 누르면 `true`로 둡니다. 닫히면 드롭다운이 `false`로 돌립니다.
    ///   - title: 무엇을 고르는지입니다(보통 칸의 VoiceOver 이름). 덮개가 뒤 칸을 가리므로 VoiceOver는 판을 이 이름으로 읽습니다.
    public func manyakDropdown<Value: Hashable>(
        isPresented: Binding<Bool>,
        title: String,
        choices: [ManyakChoice<Value>],
        selection: Value,
        onSelect: @escaping (Value) -> Void,
        action: ManyakChoiceAction? = nil
    ) -> some View {
        modifier(
            DropdownPresenter(
                isPresented: isPresented,
                title: title,
                choices: choices,
                selection: selection,
                onSelect: onSelect,
                action: action
            )
        )
    }
}

/// 판은 투명한 전체 화면 덮개에 그립니다. 스크롤 화면, 목록 행, 시트 안 어디서 열어도 다른 내용에 잘리지 않고 칸의
/// 창 좌표에 붙으며, 열린 동안 뒤가 움직이지 않아 칸과 어긋나지 않습니다. 시스템 메뉴(UIMenu)는 아래 공간이 모자라면
/// 칸을 덮는 쪽으로 밀려 쓰지 않았습니다.
private struct DropdownPresenter<Value: Hashable>: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakRowFrame) private var rowFrame
    @State private var anchor: CGRect = .zero
    @State private var isCoverPresented = false
    @State private var isMenuShown = false
    @State private var actionChosen = false

    @Binding var isPresented: Bool
    let title: String
    let choices: [ManyakChoice<Value>]
    let selection: Value
    let onSelect: (Value) -> Void
    let action: ManyakChoiceAction?

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .global)
            } action: {
                anchor = $0
            }
            .onChange(of: isPresented, initial: true) { _, open in
                if open { present() } else { close() }
            }
            .fullScreenCover(isPresented: $isCoverPresented, onDismiss: finish) {
                DropdownMenu(
                    anchor: rowAnchor,
                    isShown: isMenuShown,
                    title: title,
                    choices: choices,
                    selection: selection,
                    action: action.map { (label: $0.label, icon: $0.icon) },
                    onSelect: { value in
                        onSelect(value)
                        isPresented = false
                    },
                    onAction: {
                        actionChosen = true
                        isPresented = false
                    },
                    onDismiss: { isPresented = false }
                )
                .onAppear {
                    withAnimation(.easeOut(duration: Double(theme.motion.elementEnterMillis) / 1000)) {
                        isMenuShown = true
                    }
                }
                // 판 아래 화면이 그대로 보이도록 덮개 바탕을 비웁니다.
                .presentationBackground(.clear)
            }
            // 외부 진입으로 다른 화면이 쌓이면 동작 행 선택을 버리고 닫습니다.
            .manyakOnExternalEntry {
                actionChosen = false
                isPresented = false
            }
    }

    /// 목록 행 안이면 행 바탕 상자 전체를 칸으로 보고 그 아래에 판을 붙입니다.
    private var rowAnchor: CGRect {
        guard let frame = rowFrame?.frame, !frame.isEmpty else { return anchor }
        return frame
    }

    // 덮개의 시스템 등장과 퇴장(아래에서 밀려 올라옴)을 끄고 판만 직접 움직입니다.
    private func present() {
        if isCoverPresented {
            // 닫히는 중에 다시 열면 덮개를 그대로 두고 판만 되돌립니다.
            withAnimation(.easeOut(duration: Double(theme.motion.elementEnterMillis) / 1000)) { isMenuShown = true }
        } else {
            withoutAnimation { isCoverPresented = true }
        }
    }

    private func close() {
        guard isCoverPresented else { return }
        withAnimation(.easeIn(duration: Double(theme.motion.elementExitMillis) / 1000)) {
            isMenuShown = false
        } completion: {
            if !isPresented { withoutAnimation { isCoverPresented = false } }
        }
    }

    private func finish() {
        isMenuShown = false
        if isPresented { isPresented = false }
        guard actionChosen else { return }
        actionChosen = false
        action?.action()
    }

    private func withoutAnimation(_ body: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, body)
    }
}

/// 덮개 안의 판입니다. 칸 아래 공간에 판이 다 들어가면 아래, 아니면 위아래 중 넓은 쪽에 두고 그 공간에 맞춰 줄입니다.
private struct DropdownMenu<Value: Hashable>: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var naturalSize: CGSize?
    @State private var wrappedHeight: CGFloat?

    let anchor: CGRect
    let isShown: Bool
    let title: String
    let choices: [ManyakChoice<Value>]
    let selection: Value
    let action: (label: String, icon: ManyakIcon)?
    let onSelect: (Value) -> Void
    let onAction: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        GeometryReader { proxy in
            // 키보드를 뺀 안전 영역입니다. 판은 이 안에만 둡니다.
            let safe = proxy.frame(in: .global)
            let measured = naturalSize.map { CGSize(width: $0.width, height: wrappedHeight ?? $0.height) }
            let placement = DropdownPlacement(
                anchor: anchor,
                safe: safe,
                gap: theme.spacing.inline,
                margin: theme.spacing.gutter,
                size: measured ?? anchor.size
            )
            ZStack(alignment: .topLeading) {
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture(perform: onDismiss)
                    .accessibilityHidden(true)
                menu
                    .frame(width: placement.width, height: measured.map { _ in placement.height })
                    .background {
                        // 줄이지 않은 판의 크기와, 정한 폭에서 긴 선택지가 줄바꿈된 높이를 잽니다. 보이지 않고 VoiceOver에도
                        // 읽히지 않습니다.
                        menu
                            .fixedSize()
                            .hidden()
                            .onGeometryChange(for: CGSize.self) {
                                $0.size
                            } action: {
                                naturalSize = $0
                            }
                        menu
                            .frame(width: placement.width)
                            .fixedSize(horizontal: false, vertical: true)
                            .hidden()
                            .onGeometryChange(for: CGFloat.self) {
                                $0.size.height
                            } action: {
                                wrappedHeight = $0
                            }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(title)
                    .scaleEffect(
                        isShown || reduceMotion ? 1 : theme.motion.menuEnterStartScale,
                        anchor: placement.isBelow ? .top : .bottom
                    )
                    .opacity(isShown && measured != nil ? 1 : 0)
                    // 닫히는 동안 다른 행이 눌려 선택이 두 번 넘어가지 않게 합니다.
                    .allowsHitTesting(isShown)
                    .offset(x: placement.minX - safe.minX, y: placement.minY - safe.minY)
            }
            .accessibilityAction(.escape, onDismiss)
        }
        // 글자 크기가 바뀌면 칸이 옮겨 가 판이 엉뚱한 자리에 남으므로 닫습니다.
        .onChange(of: dynamicTypeSize) { onDismiss() }
        // 행 안에서 열어도 판의 행은 자기 눌림 덮개를 그립니다.
        .environment(\.manyakRowTouchOutset, nil)
        .environment(\.manyakRowFrame, nil)
    }

    private var menu: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: theme.spacing.inline) {
                        ForEach(choices) { choice in
                            DropdownRow(
                                label: choice.label,
                                color: theme.colors.text,
                                isSelected: choice.value == selection
                            ) {
                                onSelect(choice.value)
                            }
                            .id(choice.id)
                        }
                    }
                    .padding(theme.spacing.inline)
                }
                .frame(maxHeight: theme.sizes.menuMaxHeight)
                .scrollBounceBehavior(.basedOnSize)
                // 판이 공간에 맞춰 줄어든 뒤에도 지금 값이 보이게 높이가 정해질 때마다 맞춥니다.
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: { _ in
                    proxy.scrollTo(selection, anchor: .center)
                }
            }
            if let action {
                Rectangle()
                    .fill(theme.colors.border)
                    .frame(height: theme.sizes.borderWidth)
                DropdownRow(label: action.label, icon: action.icon, color: theme.colors.textSubtle, action: onAction)
                    .padding(theme.spacing.inline)
            }
        }
        .background(theme.colors.surfaceRaised, in: theme.shapes.control)
        .overlay {
            theme.shapes.control.strokeBorder(theme.colors.borderFloating, lineWidth: theme.sizes.inputBorderWidth)
        }
        .clipShape(theme.shapes.control)
        .shadow(
            color: theme.colors.featureCardShadow,
            radius: theme.sizes.selectMenuElevation * 2,
            y: theme.sizes.selectMenuElevation
        )
    }
}

/// 판의 자리입니다. 칸 아래에 다 들어가면 아래, 아니면 위아래 중 넓은 쪽이고 높이는 그 공간을 넘지 않습니다.
/// 폭은 칸 폭과 선택지 폭 중 넓은 쪽입니다. 칸의 앞 끝에 맞추되 화면 좌우 여백(`margin`)을 넘으면 뒤 끝에 맞추고,
/// 그래도 넘으면 여백 안 폭으로 줄입니다. 칸이 이미 여백 밖에 있으면 칸 끝까지는 씁니다.
struct DropdownPlacement {
    let isBelow: Bool
    let minX: CGFloat
    let minY: CGFloat
    let width: CGFloat
    let height: CGFloat

    init(anchor: CGRect, safe: CGRect, gap: CGFloat, margin: CGFloat, size: CGSize) {
        let below = safe.maxY - anchor.maxY - gap
        let above = anchor.minY - safe.minY - gap
        isBelow = size.height <= below || below >= above
        height = max(0, min(size.height, isBelow ? below : above))
        minY = isBelow ? anchor.maxY + gap : anchor.minY - gap - height
        let leading = min(safe.minX + margin, anchor.minX)
        let trailing = max(safe.maxX - margin, anchor.maxX)
        width = min(max(anchor.width, size.width.rounded(.up)), trailing - leading)
        minX = anchor.minX + width <= trailing ? anchor.minX : max(leading, anchor.maxX - width)
    }
}

/// 판의 행 하나입니다. 고른 행은 backgroundSelected 바탕과 끝의 체크이고 모두 글자색입니다.
private struct DropdownRow: View {
    @Environment(\.manyakTheme) private var theme

    let label: String
    var icon: ManyakIcon?
    let color: Color
    var isSelected = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: theme.spacing.compact) {
                if let icon {
                    Image(icon)
                        .resizable()
                        .renderingMode(.template)
                        .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyMedium)
                }
                Text(label)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if isSelected {
                    Image(ManyakIcon.check)
                        .resizable()
                        .renderingMode(.template)
                        .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.bodyMedium)
                }
            }
            .foregroundStyle(color)
            .padding(.horizontal, theme.spacing.controlHorizontal)
            .padding(.vertical, theme.spacing.controlVertical)
            .frame(minHeight: theme.sizes.minimumTouchTarget)
            .background(isSelected ? theme.colors.backgroundSelected : .clear, in: theme.shapes.menuItem)
        }
        .buttonStyle(.manyakPressable(theme.shapes.menuItem))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
