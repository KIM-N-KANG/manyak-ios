import ManyakDesignSystem
import SwiftUI

/// 세션 판정과 종료 정리, 저장 세션의 동의 확인 동안 두는 앱 안 시작 화면입니다.
///
/// 로고 심벌 하나만 두고 저장 세션의 동의 확인이 실패하면 그 아래에 재시도를 둡니다. 로그인 화면으로 가는 출구는 없습니다.
struct StartupScreen<Failure: View>: View {
    @Environment(\.manyakTheme) private var theme

    let showsConsentFailure: Bool
    @ViewBuilder let failure: Failure

    var body: some View {
        GeometryReader { proxy in
            ScrollView {
                VStack(spacing: theme.spacing.block) {
                    Image(ManyakIcon.manyakSymbol)
                        .resizable()
                        .scaledToFit()
                        .frame(width: theme.sizes.startupSymbol, height: theme.sizes.startupSymbol)
                        .foregroundStyle(theme.colors.brand)
                        .accessibilityElement()
                        .accessibilityLabel(Text("app_logo_description"))
                        .accessibilityAddTraits(.isImage)
                    if showsConsentFailure {
                        failure
                    }
                }
                .padding(.horizontal, theme.spacing.gutter)
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(theme.colors.surface)
    }
}

#Preview {
    StartupScreen(showsConsentFailure: false) { EmptyView() }
        .manyakTheme()
}
