import ManyakDesignSystem
import SwiftUI

/// 메인 탭 셸을 만들기 전까지 동의를 마친 회원에게 보이는 임시 루트입니다. 로그아웃만 둡니다.
struct MemberPlaceholderScreen: View {
    @Environment(\.manyakTheme) private var theme

    let onSignOut: () -> Void

    var body: some View {
        VStack(spacing: theme.spacing.block) {
            Image(ManyakIcon.logoManyak)
                .resizable()
                .scaledToFit()
                .frame(height: theme.sizes.logo)
                .accessibilityElement()
                .accessibilityLabel(Text("app_logo_description"))
                .accessibilityAddTraits(.isImage)
            ManyakTextButton(String(localized: "my_logout"), tone: .subtle, action: onSignOut)
        }
        .padding(.horizontal, theme.spacing.gutter)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.surface)
    }
}

#Preview {
    MemberPlaceholderScreen(onSignOut: {})
        .manyakTheme()
}
