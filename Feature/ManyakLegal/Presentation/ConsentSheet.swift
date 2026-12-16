import ManyakAnalytics
import ManyakCommon
import ManyakDesignSystem
import ManyakNavigation
import SwiftUI

extension View {
    /// 필수 동의 시트를 붙입니다. 로그인 화면과 시작 화면에 붙이고 시트를 열고 닫는 판정은 `store`가 합니다.
    ///
    /// 끌어내리기와 바깥 탭으로 닫히지 않고 시트 위 X의 로그아웃이나 가입 그만두기만 동의하지 않은 것으로 봅니다.
    /// 전문은 시트 위 전체 화면 덮개로 열고 닫으면 체크가 그대로인 시트로 돌아옵니다.
    ///
    /// `isOnScreen`은 시트 내용이 나타날 때 켜지고 내려가는 전환이 끝난 뒤 꺼집니다. 반투명한 시트 뒤로 비칠 아래 화면을
    /// 가리는 동안입니다. 닫기를 시작할 때 끄면 내려가는 시트 뒤로 아래 화면이 먼저 나타나 비칩니다.
    ///
    /// `isHosting`은 이 화면이 지금 시트를 띄울 곳인지입니다. 여러 화면에 붙여도 한 번에 하나만 켭니다. 전체 화면 덮개 아래의
    /// 화면은 시트를 띄울 수 없고, 둘이 같은 상태를 보고 함께 띄우려 하면 어느 쪽도 뜨지 않을 수 있습니다.
    public func consentSheet(
        _ store: ConsentStore,
        links: LegalDocumentLinks,
        analytics: any AnalyticsTracking,
        isHosting: Bool = true,
        isOnScreen: Binding<Bool>
    ) -> some View {
        modifier(
            ConsentSheetPresenter(
                store: store,
                links: links,
                analytics: analytics,
                isHosting: isHosting,
                isOnScreen: isOnScreen
            )
        )
    }
}

private struct ConsentSheetPresenter: ViewModifier {
    let store: ConsentStore
    let links: LegalDocumentLinks
    let analytics: any AnalyticsTracking
    let isHosting: Bool
    @Binding var isOnScreen: Bool

    private var isPresented: Bool {
        isHosting && store.state.isSheetPresented
    }

    func body(content: Content) -> some View {
        content
            .task { store.send(.started) }
            .sheet(
                isPresented: .constant(isPresented),
                onDismiss: {
                    // 내려가는 동안 다시 띄우라는 상태가 오면 다음 시트를 위해 가림을 유지합니다.
                    isOnScreen = isPresented
                },
                content: sheet
            )
    }

    private func sheet() -> some View {
        ConsentSheetContent(state: store.state, onIntent: { store.send($0) })
            // 상태가 바뀐 때가 아니라 시트가 나타날 때 켭니다. 시트를 처음 그리는 동안 화면이 잠시 멈춰, 상태가 바뀐 때 켜면
            // 시트가 보이기 전에 아래 화면의 버튼이 먼저 사라집니다.
            .onAppear { isOnScreen = true }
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

/// 상태만으로 그리는 동의 시트입니다. 버튼은 시트 아래에 고정해 큰 글자에서 본문이 넘쳐도 누를 수 있습니다.
///
/// 시트를 닫는 길은 로그아웃이나 가입 그만두기뿐이라 위 왼쪽 X는 그 확인을 띄우고 VoiceOver도 같은 이름으로 읽습니다.
/// 이용 제한 안내는 아래 버튼이 로그아웃이라 X를 두지 않습니다.
struct ConsentSheetContent: View {
    @Environment(\.manyakTheme) private var theme

    let state: ConsentState
    let onIntent: (ConsentIntent) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.block) {
            switch state.phase {
            case .loadFailed: ConsentHeading.loadFailed
            case .forbidden: ConsentHeading.forbidden
            case .required, .checking, .satisfied: ConsentForm(state: state, onIntent: onIntent)
            }
        }
        .manyakSheetContent(
            isLocked: state.isLocked,
            isDismissible: false,
            onClose: state.phase == .forbidden ? nil : { onIntent(.requestSignOut) },
            closeAccessibilityName: state.closeAccessibilityName,
            actionsSpacing: theme.spacing.block
        ) {
            switch state.phase {
            case .loadFailed:
                ConsentFailureActions(
                    isForbidden: false,
                    isInProgress: state.isRefreshing,
                    isLocked: state.isLocked,
                    onPrimary: { onIntent(.retry) }
                )
            case .forbidden:
                ConsentFailureActions(
                    isForbidden: true,
                    isInProgress: state.isSigningOut,
                    isLocked: state.isLocked,
                    onPrimary: { onIntent(.signOut) }
                )
            case .required, .checking, .satisfied:
                ConsentFormActions(state: state, onIntent: onIntent)
            }
        }
        .manyakConfirmationAlert(
            state.closeConfirmTitle,
            isPresented: Binding(
                get: { state.isSignOutConfirmationPresented },
                set: { isPresented in
                    if !isPresented {
                        onIntent(.dismissSignOutConfirmation)
                    }
                }
            ),
            confirmLabel: state.closeConfirmLabel,
            onConfirm: { onIntent(.signOut) }
        )
    }
}

private struct ConsentForm: View {
    @Environment(\.manyakTheme) private var theme

    let state: ConsentState
    let onIntent: (ConsentIntent) -> Void

    var body: some View {
        if state.isReconsent {
            ConsentHeading(title: "consent_reconsent_title", description: "consent_reconsent_description")
        } else {
            ConsentHeading(title: "consent_title")
        }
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
            if state.asksMarketing {
                ConsentRow(
                    label: String(localized: "consent_item_marketing", bundle: .module),
                    description: String(localized: "consent_item_marketing_description", bundle: .module),
                    isChecked: state.marketingOptIn,
                    onToggle: { onIntent(.toggleMarketing) }
                )
            }
        }
        .disabled(state.isLocked)
    }
}

private struct ConsentFormActions: View {
    @Environment(\.manyakTheme) private var theme

    let state: ConsentState
    let onIntent: (ConsentIntent) -> Void

    var body: some View {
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
        }
        .onChange(of: state.notice) { _, notice in
            // 실패 안내는 누른 버튼 위에 나타나므로 VoiceOver에 바로 알립니다.
            if let notice {
                AccessibilityNotification.Announcement(notice.message).post()
            }
        }
    }
}

/// 항목 한 줄입니다. 원형 체크만이 아니라 줄 전체가 토글이고 오른쪽 "보기"는 줄과 별개의 버튼입니다.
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
            .toggleStyle(ConsentCheckStyle())
            if let document {
                ViewDocumentButton(document: document) { onOpenDocument(document) }
            }
        }
    }
}

/// 원형 체크와 이름을 한 줄로 그리는 토글입니다. 체크 표시가 반응을 맡으므로 눌림 표시를 두지 않습니다.
private struct ConsentCheckStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            ConsentCheckRow(isOn: configuration.isOn) {
                configuration.label
            }
        }
        .buttonStyle(UnhighlightedButtonStyle())
        // 직접 그린 토글이라 VoiceOver에는 시스템 토글로 켜짐과 꺼짐을 알립니다.
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) {
                configuration.label
            }
        }
    }
}

private struct ConsentCheckRow<Label: View>: View {
    @Environment(\.manyakTheme) private var theme

    let isOn: Bool
    @ViewBuilder let label: Label

    var body: some View {
        HStack(spacing: theme.spacing.component) {
            ManyakCheckMark(isOn: isOn, scaledLike: theme.typography.bodyLarge)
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
            HStack(spacing: theme.spacing.hairline) {
                Text("consent_view_document", bundle: .module)
                    .manyakTextStyle(theme.typography.labelSmall)
                Image(ManyakIcon.chevronRight)
                    .resizable()
                    .renderingMode(.template)
                    .manyakIconFrame(theme.sizes.iconSmall, scaledLike: theme.typography.labelSmall)
            }
            .foregroundStyle(isEnabled ? theme.colors.textSubtle : theme.colors.textDisabled)
            .padding(.leading, theme.spacing.compact)
            .frame(minHeight: theme.sizes.minimumTouchTarget)
        }
        .buttonStyle(.manyakPressable(theme.shapes.menuItem))
        .accessibilityLabel(
            String(format: String(localized: "consent_view_document_description", bundle: .module), document.title)
        )
    }
}

/// 시트의 제목과 보조 설명입니다.
private struct ConsentHeading: View {
    @Environment(\.manyakTheme) private var theme

    let title: LocalizedStringKey
    var description: LocalizedStringKey?

    static var loadFailed: ConsentHeading {
        ConsentHeading(title: "consent_load_failed_title", description: "consent_load_failed_description")
    }

    static var forbidden: ConsentHeading {
        ConsentHeading(title: "consent_forbidden_title", description: "consent_forbidden_description")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.compact) {
            Text(title, bundle: .module)
                .manyakTextStyle(theme.typography.titleLarge)
                .foregroundStyle(theme.colors.text)
                .accessibilityAddTraits(.isHeader)
            if let description {
                Text(description, bundle: .module)
                    .manyakTextStyle(theme.typography.bodyLarge)
                    .foregroundStyle(theme.colors.textSubtle)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 동의 조회 실패의 재시도와 이용 제한 안내의 로그아웃 버튼입니다.
private struct ConsentFailureActions: View {
    let isForbidden: Bool
    let isInProgress: Bool
    let isLocked: Bool
    let onPrimary: () -> Void

    var body: some View {
        ManyakButton(
            String(localized: isForbidden ? "consent_logout" : "consent_load_failed_retry", bundle: .module),
            isInProgress: isInProgress,
            fillsWidth: true,
            action: onPrimary
        )
        .disabled(isLocked)
    }
}

/// 저장 세션의 동의 확인이 실패했을 때 시작 화면의 실패 자리에 두는 내용입니다. 재시도만 있고 로그아웃은 없습니다.
public struct ConsentStartFailureView: View {
    @Environment(\.manyakTheme) private var theme
    private let store: ConsentStore

    public init(store: ConsentStore) {
        self.store = store
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.block) {
            ConsentHeading.loadFailed
            ConsentFailureActions(
                isForbidden: false,
                isInProgress: store.state.isRefreshing,
                isLocked: store.state.isLocked,
                onPrimary: { store.send(.retry) }
            )
        }
    }
}

/// 시트 위 X와 그 확인의 문구입니다. 신규 가입은 아직 계정이 없으므로 로그아웃할지 묻지 않습니다.
extension ConsentState {
    private var abandonsNewSignup: Bool {
        target == .signup(isExistingMember: false)
    }

    var closeAccessibilityName: String {
        abandonsNewSignup
            ? String(localized: "consent_signup_abandon", bundle: .module)
            : String(localized: "consent_logout", bundle: .module)
    }

    var closeConfirmTitle: String {
        abandonsNewSignup
            ? String(localized: "consent_signup_abandon_confirm_title", bundle: .module)
            : String(localized: "consent_logout_confirm_title", bundle: .module)
    }

    var closeConfirmLabel: String {
        abandonsNewSignup
            ? String(localized: "consent_signup_abandon_confirm", bundle: .module)
            : String(localized: "consent_logout", bundle: .module)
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
