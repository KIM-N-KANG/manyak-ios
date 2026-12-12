import ManyakDesignSystem
import SwiftUI

/// 이 턴에서 도달한 엔딩입니다. 서버가 확정한 턴에만 그립니다. 긴 이름은 줄을 바꿉니다.
struct ChatEndingBadge: View {
    @Environment(\.manyakTheme) private var theme

    let name: String

    var body: some View {
        Text(ChatText.endingBadge(name))
            .manyakTextStyle(theme.typography.labelLarge)
            .foregroundStyle(theme.colors.textBrand)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, theme.spacing.controlVertical)
            .padding(.vertical, theme.spacing.inline)
            .background(theme.colors.backgroundBrandSubtle, in: theme.shapes.pill)
    }
}
