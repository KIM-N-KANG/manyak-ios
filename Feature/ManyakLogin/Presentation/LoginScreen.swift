import AuthenticationServices
import ManyakAnalytics
import ManyakAuth
import ManyakCommon
import ManyakDesignSystem
import ManyakNavigation
import SwiftUI

/// 로그인 그래프의 루트 화면입니다. 로그인 뒤의 이동은 루트가 세션과 동의 상태로 정합니다.
///
/// 배경 그림을 전제로 한 화면이라 시스템 모양과 관계없이 다크로 그립니다.
public struct LoginScreen: View {
    @Environment(\.manyakTheme) private var theme
    @State private var store: LoginStore
    private let signupReward: Int?
    private let isUnderSheet: Bool
    private let onOpenLegalDocument: (LegalDocument) -> Void

    /// `signupReward`는 서버 이프 정책의 가입 보상이며 아직 받지 못했으면 `nil`입니다.
    /// `isUnderSheet`는 동의 시트가 화면에 있는지입니다. 시트가 올라오기 시작할 때 켜지고 다 내려간 뒤 꺼집니다.
    public init(
        signIn: SocialSignIn,
        gate: SessionGate,
        analytics: any AnalyticsTracking,
        signupReward: Int?,
        isUnderSheet: Bool,
        onOpenLegalDocument: @escaping (LegalDocument) -> Void
    ) {
        self.init(
            store: LoginStore(signIn: signIn, gate: gate, analytics: analytics),
            signupReward: signupReward,
            isUnderSheet: isUnderSheet,
            onOpenLegalDocument: onOpenLegalDocument
        )
    }

    /// 화면 값이 다시 만들어질 때마다 Store도 새로 만들어지지만 SwiftUI는 처음 것만 씁니다.
    /// 그래서 Store는 생성자에서 부수효과를 내지 않고 화면이 보일 때 관찰을 시작합니다.
    init(
        store: LoginStore,
        signupReward: Int?,
        isUnderSheet: Bool,
        onOpenLegalDocument: @escaping (LegalDocument) -> Void
    ) {
        _store = State(wrappedValue: store)
        self.signupReward = signupReward
        self.isUnderSheet = isUnderSheet
        self.onOpenLegalDocument = onOpenLegalDocument
    }

    public var body: some View {
        LoginContent(
            state: store.state,
            signupReward: signupReward,
            onSignIn: { store.send(.signIn($0)) },
            onOpenLegalDocument: onOpenLegalDocument,
            hidesProviderButtons: isUnderSheet
        )
        // 가린 동안 버튼을 누르거나 VoiceOver가 가린 화면으로 초점을 옮기지 못하게 합니다.
        .allowsHitTesting(!isUnderSheet)
        .accessibilityHidden(isUnderSheet)
        .task { store.send(.appeared) }
        // `preferredColorScheme`은 창 전체에 걸려 이 화면 위의 동의 시트와 문서까지 다크로 만듭니다.
        // 화면 안 색 환경만 바꾸고 상태 바는 시스템이 아래 내용의 밝기에 맞춥니다.
        .environment(\.colorScheme, .dark)
        // 동의 시트는 반투명해 다크로 그린 이 화면과 카카오 노랑이 비칩니다. 시트가 화면에 있는 동안 앱 모양의 화면 바탕으로
        // 가려 시트가 저장 세션의 시작 화면 위와 같은 바탕에 놓이게 합니다. 가림은 다크 환경 밖에서 그려 앱 모양을 따릅니다.
        .overlay {
            theme.colors.surface
                .ignoresSafeArea()
                .opacity(isUnderSheet ? 1 : 0)
                .animation(
                    isUnderSheet
                        ? .easeOut(duration: Double(theme.motion.elementEnterMillis) / 1000)
                        : .easeIn(duration: Double(theme.motion.elementExitMillis) / 1000),
                    value: isUnderSheet
                )
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// 상태만으로 그리는 로그인 화면 본문입니다. 세로 공간이 모자라면 본문 전체가 스크롤됩니다.
struct LoginContent: View {
    @Environment(\.manyakTheme) private var theme

    let state: LoginState
    let signupReward: Int?
    let onSignIn: (AuthProvider) -> Void
    let onOpenLegalDocument: (LegalDocument) -> Void
    /// 아래 가림이 서서히 나타나는 동안 올라오는 시트 유리 뒤로 버튼 색이 비치지 않게 버튼은 가림보다 빨리 흐려집니다.
    /// 바로 숨기면 시트를 처음 그리느라 화면이 멈춘 사이 시트보다 먼저 버튼이 사라집니다. 다시 보일 때는 가림 아래라 바로 보입니다.
    var hidesProviderButtons = false

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    LoginHeadline()
                        .padding(.bottom, theme.spacing.block)
                    Spacer(minLength: 0)
                    VStack(spacing: 0) {
                        LoginMessages(notice: state.notice, error: state.error)
                        SignupBenefitBadge(reward: signupReward)
                            .padding(.bottom, theme.spacing.compact)
                        ProviderButtons(
                            progressProvider: state.progressProvider,
                            isLocked: state.areProvidersLocked,
                            onSignIn: onSignIn
                        )
                        .opacity(hidesProviderButtons ? 0 : 1)
                        .animation(
                            hidesProviderButtons
                                ? .easeOut(duration: Double(theme.motion.elementExitMillis) / 1000) : nil,
                            value: hidesProviderButtons
                        )
                        LegalLinks(onOpenLegalDocument: onOpenLegalDocument)
                            .padding(.top, theme.spacing.component)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, theme.spacing.block)
                }
                .padding(.horizontal, theme.spacing.gutter)
                // 세로가 넉넉하면 제목은 위, 버튼은 아래에 두고 큰 글자나 낮은 화면에서만 늘어나 스크롤이 생깁니다.
                .frame(minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background {
            LoginBackdrop()
                .ignoresSafeArea()
        }
    }
}

private struct LoginHeadline: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.component) {
            Image(ManyakIcon.logoManyak)
                .resizable()
                .scaledToFit()
                .frame(height: theme.sizes.logo)
                .padding(.top, theme.spacing.screenTop)
            Text("login_headline", bundle: .module)
                .manyakTextStyle(theme.typography.headlineSmall)
                .foregroundStyle(theme.colors.text)
                .shadow(color: theme.colors.surface, radius: theme.sizes.headlineShadowRadius)
                .accessibilityAddTraits(.isHeader)
            Text("login_subheadline", bundle: .module)
                .manyakTextStyle(theme.typography.bodyLarge)
                .foregroundStyle(theme.colors.textSubtle)
                .shadow(color: theme.colors.surface, radius: theme.sizes.headlineShadowRadius)
        }
    }
}

private struct LoginMessages: View {
    @Environment(\.manyakTheme) private var theme

    let notice: SessionEndNotice?
    let error: DomainError?

    var body: some View {
        VStack(spacing: 0) {
            if let notice {
                message(notice.message, style: theme.typography.bodyMedium)
            }
            if let text = error?.userMessage {
                message(text, style: theme.typography.bodySmall)
            }
        }
        .onChange(of: error) { _, error in
            // 실패 안내는 누른 버튼과 떨어진 자리에 나타나므로 VoiceOver에 바로 알립니다.
            if let text = error?.userMessage {
                AccessibilityNotification.Announcement(text).post()
            }
        }
    }

    private func message(_ text: String, style: ManyakTextStyle) -> some View {
        Text(text)
            .manyakTextStyle(style)
            .foregroundStyle(theme.colors.textDanger)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.bottom, theme.spacing.component)
    }
}

private struct ProviderButtons: View {
    @Environment(\.manyakTheme) private var theme

    let progressProvider: AuthProvider?
    let isLocked: Bool
    let onSignIn: (AuthProvider) -> Void

    /// 카카오, Apple, Google 순서입니다. Apple은 다른 버튼보다 작거나 스크롤 아래에 있으면 안 되어 큰 글자에서 먼저 밀려나는
    /// 맨 아래를 피합니다.
    var body: some View {
        VStack(spacing: theme.spacing.compact) {
            button(.kakao)
            AppleProviderButton(
                isInProgress: progressProvider == .apple,
                isLocked: isLocked,
                onSignIn: { onSignIn(.apple) }
            )
            button(.google)
        }
    }

    private func button(_ kind: ProviderButtonKind) -> some View {
        ProviderButton(
            kind: kind,
            isInProgress: progressProvider == kind.provider,
            isLocked: isLocked,
            onSignIn: onSignIn
        )
    }
}

/// 앱이 직접 그리는 제공자 버튼입니다. Apple은 시스템 버튼을 씁니다.
private enum ProviderButtonKind {
    case kakao
    case google

    var provider: AuthProvider {
        switch self {
        case .kakao: .kakao
        case .google: .google
        }
    }

    var label: String {
        switch self {
        case .kakao: String(localized: "login_kakao", bundle: .module)
        case .google: String(localized: "login_google", bundle: .module)
        }
    }

    var logo: ManyakIcon {
        switch self {
        case .kakao: .logoKakao
        case .google: .logoGoogle
        }
    }

    var container: KeyPath<ManyakColors, Color> {
        switch self {
        case .kakao: \.kakaoContainer
        case .google: \.googleContainer
        }
    }

    var content: KeyPath<ManyakColors, Color> {
        switch self {
        case .kakao: \.kakaoContent
        case .google: \.googleContent
        }
    }
}

private struct ProviderButton: View {
    @Environment(\.manyakTheme) private var theme

    let kind: ProviderButtonKind
    let isInProgress: Bool
    let isLocked: Bool
    let onSignIn: (AuthProvider) -> Void

    var body: some View {
        Button {
            onSignIn(kind.provider)
        } label: {
            ProviderButtonLabel(logo: kind.logo, text: kind.label)
                // 진행 중에도 문구 자리 크기를 그대로 두고 가운데에 스피너를 둡니다.
                .opacity(isInProgress ? 0 : 1)
                .overlay {
                    if isInProgress {
                        ManyakProgressView(controlSize: .small, tint: kind.content)
                    }
                }
                .foregroundStyle(theme.colors[keyPath: kind.content])
                .background(theme.colors[keyPath: kind.container], in: theme.shapes.control)
        }
        .buttonStyle(.manyakPressable(theme.shapes.control))
        .disabled(isLocked)
        // 제공자 지침 색을 지키려고 비활성 색 대신 흐리게만 합니다.
        .opacity(isLocked ? lockedOpacity : 1)
        .accessibilityLabel(kind.label)
        .accessibilityValue(isInProgress ? Text("login_in_progress", bundle: .module) : Text(verbatim: ""))
    }
}

private let lockedOpacity: Double = 0.75

/// 제공자 버튼의 내용과 크기입니다. 큰 글자에서 버튼이 함께 커지고 Apple 버튼은 같은 크기를 얻는 데만 씁니다.
private struct ProviderButtonLabel: View {
    @Environment(\.manyakTheme) private var theme

    let logo: ManyakIcon
    let text: String

    var body: some View {
        HStack(spacing: theme.spacing.compact) {
            Image(logo)
                .resizable()
                .manyakIconFrame(theme.sizes.icon, scaledLike: theme.typography.labelLarge)
            Text(text)
                .manyakTextStyle(theme.typography.labelLarge)
        }
        .padding(.vertical, theme.spacing.compact)
        .padding(.horizontal, theme.spacing.component)
        .frame(maxWidth: .infinity, minHeight: theme.sizes.control)
    }
}

/// Apple 로그인은 Apple 지침에 맞는 모양과 문구를 보장하는 시스템 버튼을 씁니다. 문구 "Apple로 계속하기"는 시스템이 기기 언어로 붙입니다.
///
/// 다크로 그리는 로그인 화면이라 흰 버튼을 쓰고, 모서리와 크기는 다른 제공자 버튼에 맞춥니다. 높이는 다른 버튼과 같은 내용을 보이지 않게
/// 깔아 얻으므로 큰 글자에서도 다른 버튼보다 작아지지 않습니다.
private struct AppleProviderButton: View {
    @Environment(\.manyakTheme) private var theme

    let isInProgress: Bool
    let isLocked: Bool
    let onSignIn: () -> Void

    var body: some View {
        ProviderButtonLabel(logo: ProviderButtonKind.kakao.logo, text: ProviderButtonKind.kakao.label)
            .hidden()
            .overlay {
                AppleIDButton(
                    cornerRadius: theme.shapes.control.cornerSize.width,
                    isEnabled: !isLocked,
                    onTap: onSignIn
                )
                // 시스템 버튼은 받은 자리보다 위아래로 1pt쯤 안쪽에 그려지므로 같은 흰 바탕을 자리 전체에 깔아 다른 버튼과 높이를 맞춥니다.
                .background(theme.colors.appleContainer, in: theme.shapes.control)
                // 흐림이 겹친 층마다 따로 걸려 아래 문구가 비치므로 진행 중에는 시스템 버튼을 숨깁니다.
                .opacity(isInProgress ? 0 : 1)
            }
            .overlay {
                // 시스템 버튼은 진행 표시가 없어 같은 색 바탕으로 덮고 다른 버튼처럼 가운데에 스피너를 둡니다.
                // 숨긴 시스템 버튼은 VoiceOver에서도 사라지므로 덮개가 시스템 문구와 진행 값을 대신 읽힙니다.
                if isInProgress {
                    theme.colors.appleContainer
                        .clipShape(theme.shapes.control)
                        .overlay { ManyakProgressView(controlSize: .small, tint: \.appleContent) }
                        .accessibilityElement()
                        .accessibilityLabel(Text(verbatim: AppleIDButton.systemLabel))
                        .accessibilityValue(Text("login_in_progress", bundle: .module))
                        .accessibilityAddTraits(.isButton)
                }
            }
            // 제공자 지침 색을 지키려고 비활성 색 대신 흐리게만 합니다.
            .compositingGroup()
            .opacity(isLocked ? lockedOpacity : 1)
    }
}

/// `ASAuthorizationAppleIDButton`을 감쌉니다. 누르면 Store에 알리고 Apple 로그인 화면은 제공자 구현이 띄웁니다.
private struct AppleIDButton: UIViewRepresentable {
    let cornerRadius: CGFloat
    let isEnabled: Bool
    let onTap: () -> Void

    /// 시스템이 기기 언어로 붙이는 버튼 문구입니다. 진행 중 덮개가 같은 문구로 읽히게 합니다.
    @MainActor static let systemLabel = makeButton().accessibilityLabel ?? ""

    private static func makeButton() -> ASAuthorizationAppleIDButton {
        ASAuthorizationAppleIDButton(authorizationButtonType: .continue, authorizationButtonStyle: .white)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onTap: onTap)
    }

    func makeUIView(context: Context) -> ASAuthorizationAppleIDButton {
        let button = Self.makeButton()
        button.addTarget(context.coordinator, action: #selector(Coordinator.tapped), for: .touchUpInside)
        return button
    }

    /// 시스템 버튼의 고유 높이(30pt)가 아니라 다른 제공자 버튼과 같은 자리 크기를 그대로 채웁니다.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: ASAuthorizationAppleIDButton, context: Context) -> CGSize? {
        guard let width = proposal.width, let height = proposal.height else { return nil }
        return CGSize(width: width, height: height)
    }

    func updateUIView(_ button: ASAuthorizationAppleIDButton, context: Context) {
        context.coordinator.onTap = onTap
        button.cornerRadius = cornerRadius
        button.isEnabled = isEnabled
    }

    @MainActor
    final class Coordinator: NSObject {
        var onTap: () -> Void

        init(onTap: @escaping () -> Void) {
            self.onTap = onTap
        }

        @objc func tapped() {
            onTap()
        }
    }
}

/// 로그인 전에도 여는 문서 링크입니다. 동의는 로그인 뒤 시트에서 받으므로 동의 간주 문구를 두지 않습니다.
private struct LegalLinks: View {
    @Environment(\.manyakTheme) private var theme

    let onOpenLegalDocument: (LegalDocument) -> Void

    var body: some View {
        HStack(spacing: theme.spacing.compact) {
            link(String(localized: "login_legal_terms", bundle: .module), document: .terms)
            Rectangle()
                .fill(theme.colors.border)
                .frame(width: theme.sizes.borderWidth, height: theme.sizes.iconTiny)
                .accessibilityHidden(true)
            link(String(localized: "login_legal_privacy", bundle: .module), document: .privacy)
        }
        .frame(maxWidth: .infinity)
    }

    private func link(_ label: String, document: LegalDocument) -> some View {
        Button {
            onOpenLegalDocument(document)
        } label: {
            Text(label)
                .underline()
                .manyakTextStyle(theme.typography.labelSmall)
                .foregroundStyle(theme.colors.textSubtle)
        }
        .buttonStyle(.manyakPressable(theme.shapes.menuItem))
        .accessibilityAddTraits(.isLink)
    }
}
