import ManyakDesignSystem
import SwiftUI

/// 오픈소스 라이선스 화면입니다. 라이선스 종류별로 묶어 항목 이름을 두고, 원문은 한 번에 하나만 펼칩니다.
/// 원문이 없는 항목은 주소를 앱 밖 브라우저로 엽니다.
public struct OpenSourceLicensesScreen: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.manyakTheme) private var theme
    @Environment(\.openURL) private var openURL
    /// 펼친 항목의 이름입니다. 화면 상태라 Store를 두지 않습니다.
    @State private var expanded: String?
    private let groups: [OpenSourceLicenseGroup]

    public init(licenses: [OpenSourceLicense]) {
        groups = OpenSourceLicenseGroups.make(licenses)
    }

    public var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: theme.spacing.block) {
                Text(MyText.openSourceDescription)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.textSubtle)
                ForEach(groups) { group in
                    VStack(alignment: .leading, spacing: theme.spacing.compact) {
                        Text(group.license.isEmpty ? MyText.openSourceOtherLicense : group.license)
                            .manyakTextStyle(theme.typography.titleMediumStrong)
                            .foregroundStyle(theme.colors.text)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(group.items, id: \.name) { item in
                            row(item)
                        }
                    }
                }
            }
            .padding(.horizontal, theme.spacing.gutter)
            .padding(.top, theme.spacing.section)
            .padding(.bottom, theme.spacing.screenBottom)
        }
        .background(theme.colors.surface)
        .navigationTitle(MyText.openSourceLicense)
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ item: OpenSourceLicense) -> some View {
        let isExpanded = expanded == item.name
        // 접근성 글자 크기에서는 이름이 꺾이지 않게 버튼을 이름 아래로 내립니다.
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: theme.spacing.inline))
            : AnyLayout(HStackLayout(spacing: theme.spacing.compact))
        return VStack(alignment: .leading, spacing: theme.spacing.compact) {
            layout {
                Text(item.name)
                    .manyakTextStyle(theme.typography.bodyMediumStrong)
                    .foregroundStyle(theme.colors.text)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityHidden(true)
                if item.text != nil {
                    ManyakTextButton(isExpanded ? MyText.openSourceCollapse : MyText.openSourceExpand, tone: .subtle) {
                        expanded = isExpanded ? nil : item.name
                    }
                    .accessibilityLabel(item.name)
                    .accessibilityValue(isExpanded ? MyText.openSourceCollapse : MyText.openSourceExpand)
                } else if let link = item.url.flatMap(URL.init(string:)) {
                    ManyakTextButton(MyText.openSourceExpand, tone: .subtle) {
                        openURL(link)
                    }
                    .accessibilityLabel(item.name)
                    .accessibilityValue(MyText.openSourceExpand)
                }
            }
            if isExpanded, let text = item.text {
                Text(text)
                    .manyakTextStyle(theme.typography.bodySmall)
                    .foregroundStyle(theme.colors.textSubtle)
                    .textSelection(.enabled)
                    .padding(theme.spacing.component)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(theme.colors.surfaceRaised, in: theme.shapes.card)
            }
        }
    }
}
