import ManyakAnalytics
import ManyakCommon
import ManyakDesignSystem
import ManyakNavigation
import SwiftUI

extension View {
    /// 필수 동의 시트를 붙입니다. 루트가 로그인 화면과 시작 화면에 붙이고 시트를 열고 닫는 판정은 `store`가 합니다.
    ///
    /// 끌어내리기와 바깥 탭으로 닫히지 않고 시트의 로그아웃만 동의하지 않은 것으로 봅니다.
    /// 전문은 시트 위 전체 화면 덮개로 열고 닫으면 체크가 그대로인 시트로 돌아옵니다.
    public func consentSheet(
        _ store: ConsentStore,
        links: LegalDocumentLinks,
        analytics: any AnalyticsTracking
    ) -> some View {
        modifier(ConsentSheetPresenter(store: store, links: links, analytics: analytics))
    }
}

private struct ConsentSheetPresenter: ViewModifier {
    let store: ConsentStore
    let links: LegalDocumentLinks
    let analytics: any AnalyticsTracking

    func body(content: Content) -> some View {
        content
            .task { store.send(.started) }
            .sheet(isPresented: .constant(store.state.isSheetPresented)) {
                ConsentSheetContent(state: store.state, onIntent: { store.send($0) })
                    .manyakSheetContent(isDismissible: false)
                    .fullScreenCover(isPresented: isViewingDocument) {
                        if let document = store.state.viewingDocument {
                            LegalDocumentCover(
                                document: document,
                                links: links,
                                analytics: analytics,
                                onClose: { store.send(.closeDocument) }
                            )
                            // 약관 다음에 처리방침을 열어도 앞 문서의 화면 상태가 남지 않게 문서마다 새로 만듭니다.
                            .id(document)
                        }
                    }
            }
    }

    private var isViewingDocument: Binding<Bool> {
        Binding(
            get: { store.state.viewingDocument != nil },
            set: { isPresented in
                if !isPresented {
                    store.send(.closeDocument)
                }
            }
        )
    }
}

/// 상태만으로 그리는 동의 시트 본문입니다.
struct ConsentSheetContent: View {
    @Environment(\.manyakTheme) private var theme

    let state: ConsentState
    let onIntent: (ConsentIntent) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.block) {
            switch state.phase {
            case .loadFailed:
                ConsentFailureContent(
                    isForbidden: false,
                    isInProgress: state.isRefreshing,
                    isLocked: state.isLocked,
                    onPrimary: { onIntent(.retry) },
                    onSignOut: { onIntent(.signOut) }
                )
            case .forbidden:
                ConsentFailureContent(
                    isForbidden: true,
                    isInProgress: state.isSigningOut,
                    isLocked: state.isLocked,
                    onPrimary: { onIntent(.signOut) },
                    onSignOut: nil
                )
            case .required, .checking, .satisfied:
                // 시트가 닫히는 동안에도 마지막 항목을 그대로 그려 내용이 먼저 사라지지 않게 합니다.
                ConsentForm(state: state, onIntent: onIntent)
            }
        }
    }
}

private struct ConsentForm: View {
    @Environment(\.manyakTheme) private var theme

    let state: ConsentState
    let onIntent: (ConsentIntent) -> Void

    var body: some View {
        Text("consent_title", bundle: .module)
            .manyakTextStyle(theme.typography.titleLarge)
            .foregroundStyle(theme.colors.text)
            .accessibilityAddTraits(.isHeader)
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            ConsentRow(
                label: String(localized: "consent_agree_all", bundle: .module),
                labelStyle: theme.typography.bodyLargeStrong,
                isChecked: state.isAllChecked,
                onToggle: { onIntent(.toggleAll) }
            )
            Rectangle()
                .fill(theme.colors.border)
                .frame(height: theme.sizes.borderWidth)
                .accessibilityHidden(true)
            ForEach(state.required, id: \.item) { required in
                ConsentRow(
                    label: required.item.label,
                    isChecked: state.checked.contains(required.item),
                    onToggle: { onIntent(.toggle(required.item)) },
                    document: required.item.document,
                    onOpenDocument: { onIntent(.openDocument($0)) }
                )
            }
            ConsentRow(
                label: String(localized: "consent_item_marketing", bundle: .module),
                description: String(localized: "consent_item_marketing_description", bundle: .module),
                isChecked: state.marketingOptIn,
                onToggle: { onIntent(.toggleMarketing) }
            )
        }
        .disabled(state.isLocked)
        VStack(spacing: theme.spacing.compact) {
            if let notice = state.notice {
                Text(notice.message)
                    .manyakTextStyle(theme.typography.bodySmall)
                    .foregroundStyle(theme.colors.textDanger)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ManyakButton(
                String(localized: "consent_submit", bundle: .module),
                isInProgress: state.isSubmitting,
                fillsWidth: true
            ) {
                onIntent(.submit)
            }
            .disabled(!state.isEveryRequiredChecked || state.isLocked)
            ConsentSignOutButton { onIntent(.signOut) }
                .disabled(state.isLocked)
        }
        .onChange(of: state.notice) { _, notice in
            // 실패 안내는 누른 버튼 위에 나타나므로 VoiceOver에 바로 알립니다.
            if let notice {
                AccessibilityNotification.Announcement(notice.message).post()
            }
        }
    }
}

/// 항목 한 줄입니다. 체크박스만이 아니라 줄 전체가 토글이고 오른쪽 "보기"는 줄과 별개의 버튼입니다.
private struct ConsentRow: View {
    @Environment(\.manyakTheme) private var theme

    let label: String
    var labelStyle: ManyakTextStyle?
    var description: String?
    let isChecked: Bool
    let onToggle: () -> Void
    var document: LegalDocument?
    var onOpenDocument: (LegalDocument) -> Void = { _ in }

    var body: some View {
        HStack(spacing: theme.spacing.compact) {
            Toggle(isOn: Binding(get: { isChecked }, set: { _ in onToggle() })) {
                VStack(alignment: .leading, spacing: theme.spacing.inline) {
                    Text(label)
                        .manyakTextStyle(labelStyle ?? theme.typography.bodyLarge)
                        .foregroundStyle(theme.colors.text)
                    if let description {
                        Text(description)
                            .manyakTextStyle(theme.typography.bodySmall)
                            .foregroundStyle(theme.colors.textSubtle)
                    }
                }
            }
            .toggleStyle(ConsentCheckboxStyle())
            if let document {
                ViewDocumentButton(document: document) { onOpenDocument(document) }
            }
        }
    }
}

/// 체크박스와 이름을 한 줄로 그리는 토글입니다. 선택 표시가 반응을 맡으므로 눌림 덮개를 두지 않습니다.
private struct ConsentCheckboxStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            ConsentCheckboxRow(isOn: configuration.isOn) {
                configuration.label
            }
        }
        .buttonStyle(UnhighlightedButtonStyle())
    }
}

private struct ConsentCheckboxRow<Label: View>: View {
    @Environment(\.manyakTheme) private var theme

    let isOn: Bool
    @ViewBuilder let label: Label

    var body: some View {
        HStack(spacing: theme.spacing.component) {
            ZStack {
                if isOn {
                    theme.shapes.checkbox.fill(theme.colors.brand)
                    Image(ManyakIcon.check)
                        .resizable()
                        .frame(width: theme.sizes.iconSmall, height: theme.sizes.iconSmall)
                        .foregroundStyle(theme.colors.textInverse)
                } else {
                    theme.shapes.checkbox.fill(theme.colors.surface)
                    theme.shapes.checkbox.strokeBorder(theme.colors.border, lineWidth: theme.sizes.selectionBorderWidth)
                }
            }
            .frame(width: theme.sizes.icon, height: theme.sizes.icon)
            label
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: theme.sizes.control)
        .contentShape(Rectangle())
    }
}

private struct UnhighlightedButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
    }
}

private struct ViewDocumentButton: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.isEnabled) private var isEnabled

    let document: LegalDocument
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("consent_view_document", bundle: .module)
                .underline()
                .manyakTextStyle(theme.typography.labelSmall)
                .foregroundStyle(isEnabled ? theme.colors.textSubtle : theme.colors.textDisabled)
                .padding(.horizontal, theme.spacing.compact)
                .frame(minHeight: theme.sizes.minimumTouchTarget)
        }
        .buttonStyle(.manyakPressedOverlay(theme.shapes.menuItem))
        .accessibilityLabel(
            String(format: String(localized: "consent_view_document_description", bundle: .module), document.title)
        )
    }
}

private struct ConsentSignOutButton: View {
    let action: () -> Void

    var body: some View {
        ManyakTextButton(String(localized: "consent_logout", bundle: .module), tone: .subtle, fillsWidth: true) {
            action()
        }
    }
}

/// 동의 조회 실패와 이용 제한 안내입니다.
///
/// `onSignOut`은 조회 실패에서 재시도 아래에 둘 로그아웃입니다. 저장 세션의 시작 화면은 앱을 떠나도 세션을 유지하므로 넘기지 않습니다.
private struct ConsentFailureContent: View {
    @Environment(\.manyakTheme) private var theme

    let isForbidden: Bool
    let isInProgress: Bool
    let isLocked: Bool
    let onPrimary: () -> Void
    let onSignOut: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.block) {
            VStack(alignment: .leading, spacing: theme.spacing.compact) {
                Text(isForbidden ? "consent_forbidden_title" : "consent_load_failed_title", bundle: .module)
                    .manyakTextStyle(theme.typography.titleLarge)
                    .foregroundStyle(theme.colors.text)
                    .accessibilityAddTraits(.isHeader)
                Text(isForbidden ? "consent_forbidden_description" : "consent_load_failed_description", bundle: .module)
                    .manyakTextStyle(theme.typography.bodyLarge)
                    .foregroundStyle(theme.colors.textSubtle)
            }
            VStack(spacing: theme.spacing.compact) {
                ManyakButton(
                    String(localized: isForbidden ? "consent_logout" : "consent_load_failed_retry", bundle: .module),
                    isInProgress: isInProgress,
                    fillsWidth: true,
                    action: onPrimary
                )
                .disabled(isLocked)
                if let onSignOut {
                    ConsentSignOutButton(action: onSignOut)
                        .disabled(isLocked)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 저장 세션의 동의 확인이 실패했을 때 시작 화면의 실패 자리에 두는 내용입니다. 재시도만 있고 로그아웃은 없습니다.
public struct ConsentStartFailureView: View {
    private let store: ConsentStore

    public init(store: ConsentStore) {
        self.store = store
    }

    public var body: some View {
        ConsentFailureContent(
            isForbidden: false,
            isInProgress: store.state.isRefreshing,
            isLocked: store.state.isLocked,
            onPrimary: { store.send(.retry) },
            onSignOut: nil
        )
    }
}

extension ConsentItem {
    fileprivate var label: String {
        switch self {
        case .age14: String(localized: "consent_item_age14", bundle: .module)
        case .terms: String(localized: "consent_item_terms", bundle: .module)
        case .privacy: String(localized: "consent_item_privacy", bundle: .module)
        }
    }

    fileprivate var document: LegalDocument? {
        switch self {
        case .age14: nil
        case .terms: .terms
        case .privacy: .privacy
        }
    }
}

extension ConsentNotice {
    fileprivate var message: String {
        switch self {
        case .retryable: String(localized: "consent_error_retryable", bundle: .module)
        case .versionMismatch: String(localized: "consent_error_version_mismatch", bundle: .module)
        }
    }
}
