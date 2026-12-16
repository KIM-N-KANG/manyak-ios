import SwiftUI

/// 제작 안내 대화창에 보일 문구입니다. 단계 문구와 버튼 이름은 그 단계를 여는 기능이 정합니다.
public struct ManyakTutorialDialogContent: Equatable, Sendable {
    public let message: String
    public let primary: String
    /// 왼쪽 글자 버튼입니다. 없으면 주 버튼만 둡니다.
    public let secondary: String?

    public init(message: String, primary: String, secondary: String? = nil) {
        self.message = message
        self.primary = primary
        self.secondary = secondary
    }
}

extension View {
    /// 마스코트가 말하는 제작 안내 대화창을 화면 전체 위에 띄웁니다. `content`가 있는 동안 열려 있습니다.
    ///
    /// 딤은 탭 바와 내비게이션 바까지 덮고 누르기를 받아 뒤 화면을 막습니다. 바깥을 눌러도 닫히지 않고 버튼으로만 닫힙니다.
    /// VoiceOver 닫기 동작은 보조 버튼이 있으면 보조 버튼, 없으면 주 버튼과 같습니다.
    ///
    /// - Parameter isExpected: 곧 열 대화창이 있습니다. 이때부터 다 내려갈 때까지 셸의 안내를 미뤄 둘이 겹쳐 사라지지 않게 합니다.
    public func manyakTutorialDialog(
        _ content: ManyakTutorialDialogContent?,
        isExpected: Bool,
        onPrimary: @escaping () -> Void,
        onSecondary: @escaping () -> Void
    ) -> some View {
        modifier(
            TutorialDialogPresenter(
                content: content,
                isExpected: isExpected,
                onPrimary: onPrimary,
                onSecondary: onSecondary
            )
        )
    }
}

private struct TutorialDialogPresenter: ViewModifier {
    let content: ManyakTutorialDialogContent?
    let isExpected: Bool
    let onPrimary: () -> Void
    let onSecondary: () -> Void

    @State private var isPresented = false
    /// 덮개가 화면에 있습니다. 다 내려간 뒤 거짓이 됩니다.
    @State private var isOnScreen = false

    func body(content view: Content) -> some View {
        view
            // 시스템 전체 화면 표시의 아래에서 올라오는 전환 대신 대화창이 직접 나타나는 모션을 씁니다.
            .onChange(of: content != nil, initial: true) { _, isOpen in
                var transaction = Transaction()
                transaction.disablesAnimations = true
                withTransaction(transaction) { isPresented = isOpen }
            }
            .fullScreenCover(
                isPresented: Binding(get: { isPresented }, set: { _ in }),
                onDismiss: { isOnScreen = false },
                content: {
                    Group {
                        if let content {
                            ManyakTutorialDialog(content: content, onPrimary: onPrimary, onSecondary: onSecondary)
                        }
                    }
                    .presentationBackground(.clear)
                    .onAppear { isOnScreen = true }
                }
            )
            .manyakHoldsShellNotices(isExpected || content != nil || isOnScreen)
    }
}

/// 제작 안내 대화창입니다. 딤 위 가운데 카드에 말하는 마스코트 프로필, 이름과 대사, 오른쪽 정렬 버튼을 둡니다.
struct ManyakTutorialDialog: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShown = false
    @AccessibilityFocusState private var isMessageFocused: Bool

    let content: ManyakTutorialDialogContent
    let onPrimary: () -> Void
    let onSecondary: () -> Void

    var body: some View {
        ZStack {
            theme.colors.tourScrim
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {}
                .accessibilityHidden(true)
            GeometryReader { proxy in
                // 큰 글자에서 카드가 화면보다 높으면 스크롤로 보입니다. 넘치지 않으면 튕기지 않고 가운데에 둡니다.
                ScrollView {
                    card
                        .padding(.horizontal, theme.spacing.component)
                        .padding(.vertical, theme.spacing.gutter)
                        .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .opacity(isShown ? 1 : 0)
        .onAppear {
            withAnimation(.easeOut(duration: Double(theme.motion.dialogEnterMillis) / 1000)) { isShown = true }
            isMessageFocused = true
        }
    }

    private var card: some View {
        VStack(alignment: .trailing, spacing: theme.spacing.gutter) {
            HStack(alignment: .top, spacing: theme.spacing.component) {
                ManyakTalkingMascot()
                    .frame(width: theme.sizes.mascotAvatar, height: theme.sizes.mascotAvatar)
                VStack(alignment: .leading, spacing: theme.spacing.inline) {
                    Text(String(localized: "create_tutorial_speaker", bundle: .module))
                        .manyakTextStyle(theme.typography.labelLarge)
                        .foregroundStyle(theme.colors.textBrand)
                    // 단계가 바뀌면 대화창은 그대로 두고 대사만 겹쳐 바꿉니다.
                    ZStack(alignment: .topLeading) {
                        Text(content.message)
                            .manyakTextStyle(theme.typography.bodyLarge)
                            .foregroundStyle(theme.colors.text)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(content.message)
                            .transition(.opacity)
                    }
                    .animation(
                        .easeInOut(duration: Double(theme.motion.elementEnterMillis) / 1000),
                        value: content.message
                    )
                }
                // 이름과 대사를 한 번에 읽고, 열리거나 대사가 바뀌면 VoiceOver 초점을 여기로 옮깁니다.
                .accessibilityElement(children: .combine)
                .accessibilityFocused($isMessageFocused)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: theme.spacing.inline) { buttons }
                VStack(alignment: .trailing, spacing: theme.spacing.inline) { buttons }
            }
        }
        .padding(theme.spacing.gutter)
        .background(theme.colors.surface, in: theme.shapes.dialog)
        .overlay {
            // 밝은 테마에서는 투명하고 어두운 테마에서만 경계가 보입니다.
            theme.shapes.dialog.strokeBorder(theme.colors.borderOverlay, lineWidth: theme.sizes.borderWidth)
        }
        .scaleEffect(isShown || reduceMotion ? 1 : theme.motion.dialogEnterStartScale)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "create_tutorial_label", bundle: .module))
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) {
            content.secondary == nil ? onPrimary() : onSecondary()
        }
        .onChange(of: content.message) { isMessageFocused = true }
    }

    /// 보조는 바탕 없는 글자 버튼, 주는 채움 버튼입니다. 보이는 높이는 40pt이고 터치 영역은 44pt로 넓힙니다.
    @ViewBuilder
    private var buttons: some View {
        if let secondary = content.secondary {
            Button(action: onSecondary) {
                Text(secondary)
                    .manyakTextStyle(theme.typography.labelLarge)
                    .foregroundStyle(theme.colors.text)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, theme.spacing.component)
                    .frame(minHeight: theme.sizes.controlCompact)
                    .manyakMinimumTouchTarget()
            }
            .buttonStyle(.borderless)
        }
        ManyakButton(content.primary, fillsHeight: true, controlSize: .regular, action: onPrimary)
            .frame(minHeight: theme.sizes.controlCompact)
            .fixedSize(horizontal: false, vertical: true)
    }
}
