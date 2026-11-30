import SwiftUI

extension View {
    /// 시스템 시트의 내용에 붙입니다. 바탕, 모서리, 끌기 표시와 전환은 시스템을 따릅니다.
    ///
    /// 높이 단계는 하나이고 내용 높이에 맞춥니다. 내용이 화면을 넘으면 큰 단계에서 본문만 스크롤합니다.
    /// 좌우와 아래 여백은 gutter이고 아래는 홈 표시기 위입니다.
    ///
    /// 제목이나 닫기를 주면 시트 위쪽에 시스템 막대를 두고 제목은 가운데, 닫기는 왼쪽 위의 시스템 닫기 버튼으로
    /// 그립니다. 확인 동작은 내용에 `ToolbarItem(placement: .confirmationAction)`을 붙여 오른쪽 위에 둡니다.
    ///
    /// - Parameters:
    ///   - title: 시트 위쪽 막대 가운데의 제목입니다. 본문에 제목을 따로 그리지 않습니다.
    ///   - isLocked: 처리 중처럼 잠깐 닫히면 안 되는 동안 `true`. 끌어내리기, 바깥 탭과 닫기 버튼으로 닫지 못하고
    ///     끌기 표시는 그대로 둡니다.
    ///   - isDismissible: 처음부터 끌어 닫을 수 없는 시트(필수 동의)는 `false`. 끌기 표시도 두지 않습니다.
    ///   - onClose: 닫기 버튼의 동작입니다. 주 동작이 없는 시트(옵션 시트)는 끌어내리기로 닫으므로 `nil`입니다.
    public func manyakSheetContent(
        title: String? = nil,
        isLocked: Bool = false,
        isDismissible: Bool = true,
        onClose: (() -> Void)? = nil
    ) -> some View {
        modifier(SheetContent(title: title, isLocked: isLocked, isDismissible: isDismissible, onClose: onClose))
    }

    /// 시스템 알림창으로 확인을 받습니다. 왼쪽은 취소 역할 "취소", 오른쪽은 확인 버튼입니다.
    ///
    /// 확인은 기본 버튼이라 강조색을 채운 모양이고, 파괴 확인은 기본 버튼으로 두지 않고 빨간 글자로 둡니다.
    /// 버튼 색은 앱 화면의 tint가 아니라 시스템 강조색(AccentColor)을 따릅니다.
    ///
    /// - Parameters:
    ///   - isDestructive: 확인이 무언가를 잃게 하면 `true`. 확인 버튼이 파괴 역할이 됩니다.
    ///   - onCancel: 취소를 따로 처리해야 하면 넘깁니다. 대부분은 `isPresented`가 꺼지는 것으로 충분합니다.
    public func manyakConfirmationAlert(
        _ title: String,
        isPresented: Binding<Bool>,
        message: String? = nil,
        confirmLabel: String,
        isDestructive: Bool = false,
        onCancel: @escaping () -> Void = {},
        onConfirm: @escaping () -> Void
    ) -> some View {
        background {
            Color.clear
                .alert(title, isPresented: isPresented) {
                    Button(String(localized: "common_cancel", bundle: .module), role: .cancel, action: onCancel)
                    if isDestructive {
                        Button(confirmLabel, role: .destructive, action: onConfirm)
                    } else {
                        Button(confirmLabel, action: onConfirm)
                            .keyboardShortcut(.defaultAction)
                    }
                } message: {
                    if let message {
                        Text(message)
                    }
                }
                // 알림창 글자는 tint를, 기본 버튼 바탕은 창의 강조색을 따릅니다. 앱 화면의 tint(초록 글자)가 내려오면
                // 기본 버튼 글자가 바탕과 같은 색이 되어 백그라운드 복귀 뒤 사라지므로 시스템 기본으로 되돌립니다.
                .tint(nil)
        }
    }
}

private struct SheetContent: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    @State private var contentHeight: CGFloat?

    let title: String?
    let isLocked: Bool
    let isDismissible: Bool
    let onClose: (() -> Void)?

    private var hasBar: Bool {
        title != nil || onClose != nil
    }

    func body(content: Content) -> some View {
        bar(
            ScrollView {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding([.horizontal, .bottom], theme.spacing.gutter)
                    .padding(.top, topPadding)
            }
            .scrollBounceBehavior(.basedOnSize)
            .onScrollGeometryChange(for: CGFloat.self) { [hasBar] geometry in
                // 위쪽 막대 높이는 위쪽 여백으로 들어오므로 막대가 있을 때만 함께 셉니다.
                geometry.contentSize.height + (hasBar ? geometry.contentInsets.top : 0)
            } action: { _, height in
                contentHeight = height
            }
        )
        // 화면보다 높은 단계는 시스템이 큰 단계로 줄이므로 그때는 본문만 스크롤됩니다.
        .presentationDetents(contentHeight.map { [.height($0)] } ?? [.large])
        .presentationDragIndicator(isDismissible ? .visible : .hidden)
        .interactiveDismissDisabled(isLocked || !isDismissible)
    }

    private var topPadding: CGFloat {
        // 막대가 끌기 표시 자리를 함께 쓰므로 막대 아래는 붙여 둡니다. 막대가 없으면 끌기 표시만큼 띄웁니다.
        if hasBar { return theme.spacing.inline }
        return isDismissible ? theme.spacing.section : theme.spacing.gutter
    }

    @ViewBuilder
    private func bar(_ body: some View) -> some View {
        if hasBar {
            NavigationStack {
                body
                    .navigationTitle(title ?? "")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        if let onClose {
                            ToolbarItem(placement: .cancellationAction) {
                                // 라벨과 접근성 이름은 시스템이 줍니다. tint를 주지 않으면 앱 강조색으로 칠해집니다.
                                Button(role: .close, action: onClose)
                                    .tint(theme.colors.text)
                                    .disabled(isLocked)
                            }
                        }
                    }
            }
        } else {
            body
        }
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
