import ManyakDesignSystem
import SwiftUI

/// 종료 정리가 재시도를 다 쓰고 멈췄을 때의 루트입니다. 이전 회원의 데이터가 남아 있을 수 있어 로그인 버튼을 두지 않습니다.
struct CleanupFailedScreen: View {
    @Environment(\.manyakTheme) private var theme

    let onRetry: () -> Void

    var body: some View {
        ManyakLoadFailedView(message: String(localized: "session_cleanup_failed"), onRetry: onRetry)
            .background(theme.colors.surface)
    }
}

#Preview {
    CleanupFailedScreen(onRetry: {})
        .manyakTheme()
}
