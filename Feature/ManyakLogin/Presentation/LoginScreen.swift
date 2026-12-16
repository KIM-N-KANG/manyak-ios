import ManyakAnalytics
import ManyakAuth
import ManyakCommon
import ManyakDesignSystem
import ManyakNavigation
import SwiftUI

/// 로그인 덮개의 첫 화면입니다. 로그인 뒤 덮개를 닫고 이어 갈 일은 루트가 세션과 동의 상태로 정합니다.
/// `NavigationStack` 안에 두면 왼쪽 위에 닫기 버튼이 생깁니다.
///
/// 배경 그림을 전제로 한 화면이라 시스템 모양과 관계없이 다크로 그립니다.
public struct LoginScreen: View {
    @Environment(\.manyakTheme) private var theme
    @State private var store: LoginStore
    private let signupReward: Int?
    private let isUnderSheet: Bool
    private let onClose: () -> Void
    private let onOpenLegalDocument: (LegalDocument) -> Void

    /// `signupReward`는 서버 이프 정책의 가입 보상이며 아직 받지 못했으면 `nil`입니다.
    /// `isUnderSheet`는 동의 시트가 화면에 있는지입니다. 시트가 올라오기 시작할 때 켜지고 다 내려간 뒤 꺼집니다.
    public init(
        signIn: SocialSignIn,
        gate: SessionGate,
        analytics: any AnalyticsTracking,
        signupReward: Int?,
        isUnderSheet: Bool,
        onClose: @escaping () -> Void,
        onOpenLegalDocument: @escaping (LegalDocument) -> Void
    ) {
        self.init(
            store: LoginStore(signIn: signIn, gate: gate, analytics: analytics),
            signupReward: signupReward,
            isUnderSheet: isUnderSheet,
            onClose: onClose,
            onOpenLegalDocument: onOpenLegalDocument
        )
    }

    /// 화면 값이 다시 만들어질 때마다 Store도 새로 만들어지지만 SwiftUI는 처음 것만 씁니다.
    /// 그래서 Store는 생성자에서 부수효과를 내지 않고 화면이 보일 때 관찰을 시작합니다.
    init(
        store: LoginStore,
        signupReward: Int?,
        isUnderSheet: Bool,
        onClose: @escaping () -> Void,
        onOpenLegalDocument: @escaping (LegalDocument) -> Void
    ) {
        _store = State(wrappedValue: store)
        self.signupReward = signupReward
        self.isUnderSheet = isUnderSheet
        self.onClose = onClose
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
        .navigationBarTitleDisplayMode(.inline)
        // 화면 안 색 환경은 시스템 막대에 닿지 않아 막대는 따로 다크로 맞춥니다.
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            // 동의 시트가 떠 있는 동안에는 시트의 X만 남깁니다.
            if !isUnderSheet {
                ToolbarItem(placement: .topBarLeading) {
                    ManyakToolbarBackButton(
                        .close,
                        accessibilityName: String(localized: "login_close", bundle: .module),
                        action: onClose
                    )
                    .disabled(store.state.isCloseLocked)
                }
            }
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
                .padding(.top, theme.spacing.compact)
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

    /// 마이 연동 칩은 서버 연동 목록 순서(`AuthProvider.allCases`)를 따르므로 이 순서와 다릅니다.
    private static let order: [AuthProvider] = [.kakao, .apple, .google]

    var body: some View {
        VStack(spacing: theme.spacing.compact) {
            ForEach(Self.order, id: \.self) { provider in
                ProviderButton(
                    provider: provider,
                    isInProgress: progressProvider == provider,
                    isLocked: isLocked,
                    onSignIn: onSignIn
                )
            }
        }
    }
}

/// 제공자 버튼의 문구, 로고와 지침 색입니다.
extension AuthProvider {
    fileprivate var buttonLabel: String {
        switch self {
        case .kakao: String(localized: "login_kakao", bundle: .module)
        case .apple: String(localized: "login_apple", bundle: .module)
        case .google: String(localized: "login_google", bundle: .module)
        }
    }

    /// 카카오와 Google 로고는 원본 색이고 Apple 로고는 템플릿이라 글자색으로 칠해집니다.
    fileprivate var buttonLogo: ManyakIcon {
        switch self {
        case .kakao: .logoKakao
        case .apple: .logoApple
        case .google: .logoGoogle
        }
    }

    fileprivate var buttonContainer: KeyPath<ManyakColors, Color> {
        switch self {
        case .kakao: \.kakaoContainer
        case .apple: \.appleContainer
        case .google: \.googleContainer
        }
    }

    fileprivate var buttonContent: KeyPath<ManyakColors, Color> {
        switch self {
        case .kakao: \.kakaoContent
        case .apple: \.appleContent
        case .google: \.googleContent
        }
    }
}

private struct ProviderButton: View {
    @Environment(\.manyakTheme) private var theme

    let provider: AuthProvider
    let isInProgress: Bool
    let isLocked: Bool
    let onSignIn: (AuthProvider) -> Void

    var body: some View {
        Button {
            onSignIn(provider)
        } label: {
            ProviderButtonLabel(provider: provider)
                // 진행 중에도 문구 자리 크기를 그대로 두고 가운데에 스피너를 둡니다.
                .opacity(isInProgress ? 0 : 1)
                .overlay {
                    if isInProgress {
                        ManyakProgressView(controlSize: .small, tint: provider.buttonContent)
                    }
                }
                .foregroundStyle(theme.colors[keyPath: provider.buttonContent])
                .background(theme.colors[keyPath: provider.buttonContainer], in: theme.shapes.control)
        }
        .buttonStyle(.manyakPressable(theme.shapes.control))
        .disabled(isLocked)
        // 제공자 지침 색을 지키려고 비활성 색 대신 흐리게만 합니다.
        .opacity(isLocked ? lockedOpacity : 1)
        .accessibilityLabel(provider.buttonLabel)
        .accessibilityValue(isInProgress ? Text("login_in_progress", bundle: .module) : Text(verbatim: ""))
    }
}

private let lockedOpacity: Double = 0.75

/// 제공자 버튼의 내용과 크기입니다. 세 버튼이 같은 글자 역할을 읽어 큰 글자에서도 같은 크기로 함께 커집니다.
private struct ProviderButtonLabel: View {
    @Environment(\.manyakTheme) private var theme

    let provider: AuthProvider

    var body: some View {
        HStack(spacing: theme.spacing.compact) {
            Image(provider.buttonLogo)
                .resizable()
                .scaledToFit()
                .manyakIconFrame(theme.sizes.icon, scaledLike: theme.typography.labelLarge)
            Text(provider.buttonLabel).manyakTextStyle(theme.typography.labelLarge)
        }
        .padding(.vertical, theme.spacing.compact)
        .padding(.horizontal, theme.spacing.component)
        .frame(maxWidth: .infinity, minHeight: theme.sizes.control)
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
