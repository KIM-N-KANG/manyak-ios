import SwiftUI
import UIKit

/// 시트 막대 오른쪽 위의 확인 버튼입니다. 시스템 확인 역할 버튼(체크 표시)으로 그리고 읽는 이름만 따로 둡니다.
public struct ManyakSheetConfirmation {
    let accessibilityName: String
    let isEnabled: Bool
    let isInProgress: Bool
    let isDestructive: Bool
    let action: () -> Void

    /// - Parameters:
    ///   - accessibilityName: VoiceOver가 읽는 동작 이름입니다(예: "추가하기", "신고하기").
    ///   - isEnabled: 입력이 모자라 누를 수 없으면 `false`입니다.
    ///   - isInProgress: 보내는 중이면 `true`. 버튼 자리에 진행 표시를 둡니다.
    ///   - isDestructive: 신고처럼 되돌릴 수 없는 확인이면 `true`. 위험 색 바탕입니다.
    public init(
        _ accessibilityName: String,
        isEnabled: Bool = true,
        isInProgress: Bool = false,
        isDestructive: Bool = false,
        action: @escaping () -> Void
    ) {
        self.accessibilityName = accessibilityName
        self.isEnabled = isEnabled
        self.isInProgress = isInProgress
        self.isDestructive = isDestructive
        self.action = action
    }
}

extension View {
    /// 시스템 시트의 내용에 붙입니다. 앱의 모든 아래 시트가 같은 껍데기를 씁니다.
    ///
    /// 바탕, 재질, 모서리, 끌기 표시와 전환은 시스템 기본 시트 그대로이고 앱이 칠하지 않습니다.
    /// 높이 단계는 하나이고 내용 높이에 맞춥니다. 내용이 화면을 넘으면 큰 단계에서 본문만 스크롤합니다.
    /// 행을 펼치는 것처럼 내용 높이가 바뀌면 시트 높이도 시스템 애니메이션으로 따라갑니다.
    /// 좌우 여백은 sheetGutter, 아래 여백은 gutter이고 아래는 홈 표시기 위입니다.
    ///
    /// 제목을 주면 시트 위쪽에 시스템 막대를 두고 시스템 시트처럼 왼쪽 위에 닫기, 가운데에 제목, 확인이 있으면 오른쪽 위에
    /// 확인 버튼을 둡니다. 화면 헤더의 왼쪽 제목과 달리 아래 시트는 iOS 시트 배치를 따릅니다. 끌어내리기와 바깥 탭으로도
    /// 닫힙니다.
    ///
    /// - Parameters:
    ///   - title: 시트 위쪽 막대의 제목입니다. 본문에 제목을 따로 그리지 않습니다.
    ///   - subtitle: 제목 아래 작은 글자입니다. 옵션 시트의 대상 종류(예: "스토리")를 둡니다.
    ///   - isLocked: 처리 중처럼 잠깐 닫히면 안 되는 동안 `true`. 끌어내리기, 바깥 탭과 닫기 버튼으로 닫지 못합니다.
    ///   - isDismissible: 처음부터 끌어 닫을 수 없는 시트(필수 동의)는 `false`.
    ///   - ownsScrolling: 내용이 스스로 스크롤하면(`List`) `true`. 시트가 내용을 스크롤로 감싸지 않고, 목록의 바탕과
    ///     행 바탕은 칠하지 않고 시스템 시트 바탕을 따릅니다.
    ///   - fitsContent: 스스로 스크롤하는 내용도 시트 높이를 내용 높이에 맞추면 `true`(옵션 시트처럼 짧은 묶음 목록).
    ///     `false`면 높이 단계를 정하지 않습니다(따로 주지 않으면 큰 단계). 감싸는 내용은 늘 내용 높이에 맞춥니다.
    ///   - confirmation: 오른쪽 위 확인 버튼입니다. 입력을 받아 확정하는 시트(키워드 추가, 신고)만 둡니다.
    ///   - balancesTitle: 제목이 길 수 있는 시트(대상 이름을 제목으로 쓰는 옵션 시트)는 `true`. 닫기나 확인이
    ///     한쪽에만 있으면 반대쪽에 같은 폭의 빈 자리를 두어 긴 제목도 가운데에서 한 줄로 말줄임합니다. 내용이 막대에
    ///     항목을 직접 두는 시트(이프 내역의 새로고침)는 그 항목이 밀리므로 켜지 않습니다.
    ///   - onClose: 닫기 버튼의 동작입니다. `nil`이면 닫기 버튼 없이 끌어내리기와 바깥 탭으로만 닫습니다.
    public func manyakSheetContent(
        title: String? = nil,
        subtitle: String? = nil,
        isLocked: Bool = false,
        isDismissible: Bool = true,
        ownsScrolling: Bool = false,
        fitsContent: Bool = false,
        confirmation: ManyakSheetConfirmation? = nil,
        balancesTitle: Bool = false,
        onClose: (() -> Void)? = nil
    ) -> some View {
        modifier(
            SheetContent(
                title: title,
                subtitle: subtitle,
                isLocked: isLocked,
                isDismissible: isDismissible,
                ownsScrolling: ownsScrolling,
                fitsContent: fitsContent,
                confirmation: confirmation,
                balancesTitle: balancesTitle,
                onClose: onClose
            )
        )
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
                // 알림창 글자는 tint를, 기본 버튼 바탕은 창의 강조색을 따릅니다. 앱 화면의 tint(글자색)가 내려오면
                // 기본 버튼 글자가 바탕과 같은 색이 되어 보이지 않으므로 시스템 기본으로 되돌립니다.
                .tint(nil)
        }
    }
}

private struct SheetContent: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    @State private var contentHeight: CGFloat?

    let title: String?
    let subtitle: String?
    let isLocked: Bool
    let isDismissible: Bool
    let ownsScrolling: Bool
    let fitsContent: Bool
    let confirmation: ManyakSheetConfirmation?
    let balancesTitle: Bool
    let onClose: (() -> Void)?

    private var hasBar: Bool {
        title != nil || onClose != nil || confirmation != nil
    }

    func body(content: Content) -> some View {
        Group {
            if !ownsScrolling {
                fittedBody(content)
            } else if fitsContent {
                fittedList(content.environment(\.manyakIsSheetContent, true))
            } else {
                bar(content.environment(\.manyakIsSheetContent, true))
            }
        }
        .interactiveDismissDisabled(isLocked || !isDismissible)
    }

    /// 묶음 목록은 스스로 스크롤하므로 감싸지 않고 목록 내용 높이를 잽니다. 목록이 첫 묶음 위와 마지막 묶음 아래에 주는
    /// 기본 여백(화면용으로 약 35pt) 대신 다른 시트 본문(`fittedBody`)과 같은 위아래 여백을 둡니다. 묶음 사이 간격은
    /// 목록 그대로입니다.
    private func fittedList(_ list: some View) -> some View {
        bar(
            list
                .contentMargins(.top, topPadding, for: .scrollContent)
                .contentMargins(.bottom, theme.spacing.gutter, for: .scrollContent)
                .scrollBounceBehavior(.basedOnSize)
                .onScrollGeometryChange(for: CGFloat.self) { [hasBar] geometry in
                    geometry.contentSize.height + (hasBar ? geometry.contentInsets.top : 0)
                } action: { _, height in
                    contentHeight = height
                }
        )
        .background(SheetHeightDriver(height: contentHeight))
    }

    private func fittedBody(_ content: Content) -> some View {
        bar(
            ScrollView {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, theme.spacing.sheetGutter)
                    .padding(.bottom, theme.spacing.gutter)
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
        .background(SheetHeightDriver(height: contentHeight))
    }

    private var topPadding: CGFloat {
        // 막대 아래는 붙여 둡니다. 막대가 없으면 시트의 둥근 모서리에서 띄웁니다.
        hasBar ? theme.spacing.inline : theme.spacing.section
    }

    @ViewBuilder
    private func bar(_ body: some View) -> some View {
        if hasBar {
            NavigationStack {
                subtitled(body)
                    .navigationTitle(title ?? "")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        if let onClose {
                            ToolbarItem(placement: .cancellationAction) {
                                // 라벨과 접근성 이름은 시스템이 줍니다. 다크의 AccentColor는 글자색보다 어두우므로 막대의 다른 아이콘과 같은 text 색을 직접 줍니다.
                                Button(role: .close, action: onClose)
                                    .tint(theme.colors.text)
                                    .disabled(isLocked)
                            }
                        }
                        if let confirmation {
                            ToolbarItem(placement: .confirmationAction) {
                                confirmButton(confirmation)
                            }
                        } else if balancesTitle, onClose != nil {
                            balancingItem(.confirmationAction)
                        }
                        if balancesTitle, confirmation != nil, onClose == nil {
                            balancingItem(.cancellationAction)
                        }
                    }
            }
        } else {
            body
        }
    }

    /// 버튼이 한쪽에만 있으면 반대쪽에 같은 폭의 빈 항목을 둡니다. 시스템 막대는 가운데에 다 들어가지 않는 제목을
    /// 버튼 옆 남은 폭에 왼쪽부터 놓으므로, 긴 제목도 양쪽이 같은 폭 안에서 가운데에 놓이고 말줄임되게 합니다.
    private func balancingItem(_ placement: ToolbarItemPlacement) -> some ToolbarContent {
        ToolbarItem(placement: placement) {
            Color.clear
                .frame(width: theme.sizes.minimumTouchTarget, height: theme.sizes.minimumTouchTarget)
                .accessibilityHidden(true)
        }
        .sharedBackgroundVisibility(.hidden)
    }

    @ViewBuilder
    private func confirmButton(_ confirmation: ManyakSheetConfirmation) -> some View {
        if confirmation.isInProgress {
            ManyakProgressView(controlSize: .regular)
        } else {
            // 모양은 시스템 확인 버튼(강조 바탕의 체크) 그대로 두고 바탕색만 앱 강조색 대신 글자색으로 줍니다.
            Button(role: .confirm, action: confirmation.action)
                .accessibilityLabel(confirmation.accessibilityName)
                .tint(confirmation.isDestructive ? theme.colors.backgroundDangerBold : theme.colors.text)
                .disabled(!confirmation.isEnabled)
        }
    }

    @ViewBuilder
    private func subtitled(_ body: some View) -> some View {
        if let subtitle {
            body.navigationSubtitle(subtitle)
        } else {
            body
        }
    }
}

extension EnvironmentValues {
    /// 스스로 스크롤하는 내용(`ownsScrolling`)을 담은 시트 껍데기 안이면 `true`. 목록이 화면 바탕을 칠하지 않고
    /// 시스템 시트 바탕을 그대로 둡니다.
    @Entry var manyakIsSheetContent = false
}

/// 시트 높이를 시스템 시트 컨트롤러의 사용자 정의 높이 단계로 맞춥니다. 처음 높이는 바로 쓰고, 그 뒤 바뀐 높이는
/// 시스템 시트 애니메이션으로 옮깁니다. 화면보다 높으면 큰 단계 높이에서 멈추고 본문만 스크롤됩니다.
///
/// SwiftUI의 `presentationDetents`로 높이를 바꾸면 시트가 한 프레임에 바뀌어 안쪽 펼침 애니메이션과 어긋납니다.
/// `withAnimation`, 선택 단계 옮기기도 iOS 27.2 시뮬레이터 녹화에서 같았으므로 UIKit 시트 컨트롤러의
/// `animateChanges`로 바꿉니다.
private struct SheetHeightDriver: UIViewRepresentable {
    let height: CGFloat?

    func makeUIView(context: Context) -> DriverView { DriverView() }

    func updateUIView(_ view: DriverView, context: Context) {
        view.height = height
    }

    final class DriverView: UIView {
        private static let detentID = UISheetPresentationController.Detent.Identifier("manyak.sheet.content")
        /// 높이 단계 해석기가 이 뷰 대신 붙잡는 마지막 높이입니다. 닫히는 도중 뷰가 먼저 해제돼도 시트가 큰 단계로 튀지 않습니다.
        private let applied = AppliedHeight()

        var height: CGFloat? {
            didSet { apply() }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply()
        }

        /// SwiftUI가 다른 표시 설정을 바꾸며 단계를 되돌렸을 수 있으므로 높이가 같아도 단계가 남아 있는지 봅니다.
        private func apply() {
            guard let height, window != nil, let sheet = sheetController else { return }
            let hasDetent = sheet.detents.contains { $0.identifier == Self.detentID }
            guard height != applied.value || !hasDetent else { return }
            let isResize = hasDetent && applied.value != nil
            applied.value = height
            guard !isResize else {
                sheet.animateChanges { sheet.invalidateDetents() }
                return
            }
            sheet.detents = [
                .custom(identifier: Self.detentID) { [applied] context in
                    min(applied.value ?? context.maximumDetentValue, context.maximumDetentValue)
                }
            ]
            sheet.selectedDetentIdentifier = Self.detentID
        }

        /// 이 뷰를 담은 시트의 컨트롤러입니다. 시트 안에서 다시 띄운 덮개나 시트가 아닌 화면에서는 `nil`이라 바깥 시트를 건드리지 않습니다.
        private var sheetController: UISheetPresentationController? {
            guard
                var root = sequence(first: self as UIResponder, next: { $0.next })
                    .lazy.compactMap({ $0 as? UIViewController }).first
            else { return nil }
            while let parent = root.parent { root = parent }
            guard root.presentingViewController != nil else { return nil }
            return root.sheetPresentationController
        }
    }
}

@MainActor
private final class AppliedHeight {
    var value: CGFloat?
}
