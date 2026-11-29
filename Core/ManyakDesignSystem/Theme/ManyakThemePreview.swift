#if DEBUG
    import SwiftUI

    /// 토큰 확인용 미리보기입니다. 색, 글자 역할과 아이콘을 한 화면에 그립니다. 출시 빌드에는 들어가지 않습니다.
    struct ManyakThemePreview: View {
        @Environment(\.manyakTheme) private var theme

        init() {
            ManyakFonts.register()
        }

        var body: some View {
            ScrollView {
                VStack(alignment: .leading, spacing: theme.spacing.section) {
                    colors
                    typography
                    icons
                }
                .padding(theme.spacing.gutter)
            }
            .background(theme.colors.surface)
        }

        private var colors: some View {
            let swatches = Mirror(reflecting: theme.colors).children.compactMap { child in
                (child.value as? Color).map { (name: child.label ?? "", color: $0) }
            }
            return LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: theme.spacing.compact)]) {
                ForEach(swatches, id: \.name) { swatch in
                    VStack(spacing: theme.spacing.inline) {
                        theme.shapes.thumbnail
                            .fill(swatch.color)
                            .overlay(
                                theme.shapes.thumbnail.stroke(theme.colors.border, lineWidth: theme.sizes.borderWidth)
                            )
                            .frame(height: theme.sizes.control)
                        Text(swatch.name)
                            .manyakTextStyle(theme.typography.labelTiny)
                            .foregroundStyle(theme.colors.textSubtle)
                    }
                }
            }
        }

        private var typography: some View {
            let roles = Mirror(reflecting: theme.typography).children.compactMap { child in
                (child.value as? ManyakTextStyle).map { (name: child.label ?? "", style: $0) }
            }
            return VStack(alignment: .leading, spacing: theme.spacing.compact) {
                ForEach(roles, id: \.name) { role in
                    Text(verbatim: "\(role.name) 마냑 스토리의 다음 장면을 이어 써요")
                        .manyakTextStyle(role.style)
                }
            }
        }

        private var icons: some View {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: theme.sizes.minimumTouchTarget))]) {
                ForEach(ManyakIcon.allCases, id: \.self) { icon in
                    Image(icon)
                        .resizable()
                        .scaledToFit()
                        .frame(height: theme.sizes.tabIcon)
                        .foregroundStyle(theme.colors.text)
                }
            }
        }
    }

    #Preview("라이트") {
        ManyakThemePreview()
            .manyakTheme()
    }

    #Preview("다크, 큰 글자") {
        ManyakThemePreview()
            .manyakTheme()
            .preferredColorScheme(.dark)
            .dynamicTypeSize(.accessibility3)
    }
#endif
