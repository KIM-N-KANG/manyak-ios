import SwiftUI

extension View {
    /// 시스템 시트의 내용에 붙입니다. 바탕, 모서리, 끌기 표시와 전환은 시스템을 따릅니다.
    ///
    /// 높이 단계는 하나이고 내용 높이에 맞춥니다. 내용이 화면을 넘으면 큰 단계에서 본문만 스크롤합니다.
    /// 좌우와 아래 여백은 gutter이고 아래는 홈 표시기 위입니다.
    ///
    /// - Parameters:
    ///   - isLocked: 처리 중처럼 잠깐 닫히면 안 되는 동안 `true`. 끌어내리기와 바깥 탭으로 닫지 못하고
    ///     끌기 표시는 그대로 둡니다.
    ///   - isDismissible: 처음부터 끌어 닫을 수 없는 시트(필수 동의)는 `false`. 끌기 표시도 두지 않습니다.
    public func manyakSheetContent(isLocked: Bool = false, isDismissible: Bool = true) -> some View {
        modifier(SheetContent(isLocked: isLocked, isDismissible: isDismissible))
    }

    /// 시스템 알림창으로 확인을 받습니다. 머무르는 쪽 버튼 "닫기"는 취소 역할입니다.
    ///
    /// - Parameter isDestructive: 확인이 무언가를 잃게 하면 `true`. 확인 버튼이 파괴 역할이 됩니다.
    public func manyakConfirmationAlert(
        _ title: String,
        isPresented: Binding<Bool>,
        message: String? = nil,
        cancelLabel: String? = nil,
        confirmLabel: String,
        isDestructive: Bool = false,
        onConfirm: @escaping () -> Void
    ) -> some View {
        alert(title, isPresented: isPresented) {
            // 취소 문구는 기본 "닫기"이고 화면이 "남겨두기"처럼 따로 정할 수 있습니다.
            Button(cancelLabel ?? String(localized: "common_close", bundle: .module), role: .cancel) {}
            Button(confirmLabel, role: isDestructive ? .destructive : nil, action: onConfirm)
        } message: {
            if let message {
                Text(message)
            }
        }
    }
}

private struct SheetContent: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    @State private var contentHeight: CGFloat?

    let isLocked: Bool
    let isDismissible: Bool

    func body(content: Content) -> some View {
        ScrollView {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding([.horizontal, .bottom], theme.spacing.gutter)
                // 끌기 표시가 있으면 표시가 차지하는 자리만큼 더 띄웁니다.
                .padding(.top, isDismissible ? theme.spacing.section : theme.spacing.gutter)
        }
        .scrollBounceBehavior(.basedOnSize)
        .onScrollGeometryChange(for: CGFloat.self) { geometry in
            geometry.contentSize.height
        } action: { _, height in
            contentHeight = height
        }
        // 화면보다 높은 단계는 시스템이 큰 단계로 줄이므로 그때는 본문만 스크롤됩니다.
        .presentationDetents(contentHeight.map { [.height($0)] } ?? [.large])
        .presentationDragIndicator(isDismissible ? .visible : .hidden)
        .interactiveDismissDisabled(isLocked || !isDismissible)
    }
}

/// 주 동작 버튼 바로 아래에 두는 전체 폭 "닫기" 버튼입니다. 주 동작이 없는 시트에는 두지 않습니다.
public struct ManyakSheetCloseButton: View {
    @Environment(\.manyakTheme) private var theme

    private let action: () -> Void

    public init(action: @escaping () -> Void) {
        self.action = action
    }

    public var body: some View {
        ManyakTextButton(
            String(localized: "common_close", bundle: .module),
            tone: .subtle,
            fillsWidth: true,
            action: action
        )
        .padding(.top, theme.spacing.compact)
    }
}

/// 옵션 시트의 내용입니다. 머리글 아래에 옵션 행을 둡니다. 닫기 버튼은 두지 않습니다.
///
/// 시트를 여닫는 상태는 쓰는 화면이 갖고, 내용에 `manyakSheetContent()`를 붙여 시스템 시트로 띄웁니다.
/// 파괴 항목은 맨 아래에 둡니다.
public struct ManyakOptionsSheet<Options: View>: View {
    @Environment(\.manyakTheme) private var theme

    private let kind: String?
    private let title: String
    private let options: Options

    /// - Parameter kind: 제목 위의 종류 문구입니다. 대상이 화면 자체인 시트는 `nil`입니다.
    public init(kind: String? = nil, title: String, @ViewBuilder options: () -> Options) {
        self.kind = kind
        self.title = title
        self.options = options()
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.gutter) {
            VStack(alignment: .leading, spacing: theme.spacing.inline) {
                if let kind {
                    Text(kind)
                        .manyakTextStyle(theme.typography.bodyMedium)
                        .foregroundStyle(theme.colors.textSubtle)
                }
                Text(title)
                    .manyakTextStyle(theme.typography.titleLarge)
                    .foregroundStyle(theme.colors.text)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
            }
            .accessibilityElement(children: .combine)
            VStack(spacing: 0) {
                options
            }
        }
    }
}

/// 옵션 시트의 행 하나입니다. 처리 중에는 오른쪽에 스피너를 두고 누를 수 없으며 줄 크기는 그대로입니다.
public struct ManyakOptionRow: View {
    @Environment(\.manyakTheme) private var theme

    private let icon: ManyakIcon
    private let label: String
    private let isDestructive: Bool
    private let isInProgress: Bool
    private let action: () -> Void

    public init(
        _ label: String,
        icon: ManyakIcon,
        isDestructive: Bool = false,
        isInProgress: Bool = false,
        action: @escaping () -> Void
    ) {
        self.icon = icon
        self.label = label
        self.isDestructive = isDestructive
        self.isInProgress = isInProgress
        self.action = action
    }

    public var body: some View {
        let color = isDestructive ? theme.colors.textDanger : theme.colors.text
        Button(action: action) {
            HStack(spacing: theme.spacing.component) {
                Image(icon)
                    .resizable()
                    .manyakIconFrame(theme.sizes.icon, scaledLike: theme.typography.bodyLarge)
                Text(label)
                    .manyakTextStyle(theme.typography.bodyLarge)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if isInProgress {
                    ManyakProgressView(controlSize: .small)
                        .manyakIconFrame(theme.sizes.icon, scaledLike: theme.typography.bodyLarge)
                }
            }
            .foregroundStyle(color)
            .padding(.horizontal, theme.spacing.compact)
            .frame(minHeight: theme.sizes.control)
        }
        .buttonStyle(.manyakPressable(theme.shapes.menuItem))
        .disabled(isInProgress)
    }
}
