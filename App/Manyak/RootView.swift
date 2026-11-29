import ManyakDesignSystem
import SwiftUI

/// 저장소 뼈대 단계의 자리 표시 화면입니다. 메인 탭 셸을 구현하면 바꿉니다.
struct RootView: View {
    @Environment(\.manyakTheme) private var theme

    var body: some View {
        Text("마냑")
            .manyakTextStyle(theme.typography.headlineSmall)
    }
}

#Preview {
    RootView()
        .manyakTheme()
}
