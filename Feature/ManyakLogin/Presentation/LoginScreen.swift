import ManyakAnalytics
import ManyakAuth
import ManyakCommon
import ManyakDesignSystem
import ManyakNavigation
import SwiftUI
import UIKit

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

/// Apple 지침은 직접 그린 버튼의 문구 크기를 버튼 높이의 43%로 두게 해 시스템 버튼과 같은 비율을 지킵니다.
private let appleTitleToHeight: CGFloat = 0.43
/// Apple 지침의 문구와 버튼 오른쪽 끝 사이 최소 여백(버튼 폭의 8%)입니다.
private let appleMinimumTitleMargin: CGFloat = 0.08

/// 제공자 버튼의 내용과 크기입니다. 큰 글자에서 버튼이 함께 커집니다.
///
/// 세 버튼의 높이는 같은 글자 역할로 그린 카카오 내용이 정합니다. Apple은 그 자리를 보이지 않게 깔아 높이를 얻고,
/// 문구만 그 높이에 비례하는 크기로 위에 그립니다. 그래서 큰 글자에서도 Apple 버튼이 다른 버튼보다 작아지지 않습니다.
private struct ProviderButtonLabel: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    let provider: AuthProvider

    var body: some View {
        if provider == .apple {
            content(logo: AuthProvider.kakao.buttonLogo) {
                Text(AuthProvider.kakao.buttonLabel).manyakTextStyle(theme.typography.labelLarge)
            }
            .hidden()
            .overlay {
                GeometryReader { proxy in
                    let style = theme.typography.labelLarge
                    let size = appleTitleSize(in: proxy.size)
                    content(logo: provider.buttonLogo) {
                        // 위에서 내려온 행간이 남지 않게 같은 글자 역할의 행간 비율을 함께 겁니다.
                        Text(provider.buttonLabel)
                            .font(.custom(style.face.rawValue, fixedSize: size))
                            .lineHeight(.exact(points: size * style.lineHeight / style.size))
                            .lineLimit(1)
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height)
                }
            }
        } else {
            content(logo: provider.buttonLogo) {
                Text(provider.buttonLabel).manyakTextStyle(theme.typography.labelLarge)
            }
        }
    }

    /// 글꼴과 굵기는 다른 버튼의 글자 역할을 따르고 크기만 버튼 높이에 비례합니다.
    /// 접근성 큰 글자에서 비례한 크기가 한 줄 폭을 넘으면 폭에 맞게 줄입니다.
    private func appleTitleSize(in size: CGSize) -> CGFloat {
        let proportional = size.height * appleTitleToHeight
        let reference: CGFloat = 100
        let font =
            UIFont(name: theme.typography.labelLarge.face.rawValue, size: reference)
            ?? .systemFont(ofSize: reference, weight: .medium)
        let width = (provider.buttonLabel as NSString).size(withAttributes: [.font: font]).width
        let logo = theme.typography.labelLarge.scaled(theme.sizes.icon, for: dynamicTypeSize)
        // 가운데 맞춤이라 좌우에 같은 여백을 두어 문구와 오른쪽 끝 사이가 지침의 최소 여백 이상이 되게 합니다.
        let margin = max(theme.spacing.component, size.width * appleMinimumTitleMargin)
        let available = size.width - margin * 2 - logo - theme.spacing.compact
        guard width > 0, available > 0 else { return proportional }
        return min(proportional, (available / width * reference).rounded(.down))
    }

    private func content(logo: ManyakIcon, @ViewBuilder title: () -> some View) -> some View {
        HStack(spacing: theme.spacing.compact) {
            Image(logo)
                .resizable()
                .scaledToFit()
                .manyakIconFrame(theme.sizes.icon, scaledLike: theme.typography.labelLarge)
            title()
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
