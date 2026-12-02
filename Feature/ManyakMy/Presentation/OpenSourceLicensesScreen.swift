import ManyakDesignSystem
import SwiftUI

/// 오픈소스 라이선스 화면입니다. 시스템 목록에 라이선스 종류별 섹션을 두고, 원문은 펼침 행으로 한 번에 하나만 펼칩니다.
/// 원문이 없는 항목은 주소를 앱 밖 브라우저로 여는 링크 행입니다.
public struct OpenSourceLicensesScreen: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.manyakTheme) private var theme
    /// 펼친 항목의 이름입니다. 화면 상태라 Store를 두지 않습니다.
    @State private var expanded: String?
    private let groups: [OpenSourceLicenseGroup]

    public init(licenses: [OpenSourceLicense]) {
        groups = OpenSourceLicenseGroups.make(licenses)
    }

    public var body: some View {
        List {
            Text(MyText.openSourceDescription)
                .manyakTextStyle(theme.typography.bodyMedium)
                .foregroundStyle(theme.colors.textSubtle)
                .listRowBackground(theme.colors.surface)
                .listRowSeparator(.hidden)
            ForEach(groups) { group in
                Section {
                    ForEach(group.items, id: \.name) { item in
                        row(item)
                            .listRowBackground(theme.colors.surfaceRaised)
                    }
                } header: {
                    Text(group.license.isEmpty ? MyText.openSourceOtherLicense : group.license)
                        .manyakTextStyle(theme.typography.labelLarge)
                        .foregroundStyle(theme.colors.textSubtle)
                        .textCase(nil)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(theme.colors.surface)
        .navigationTitle(MyText.openSourceLicense)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func row(_ item: OpenSourceLicense) -> some View {
        if let text = item.text {
            DisclosureGroup(isExpanded: isExpanded(item.name)) {
                Text(text)
                    .manyakTextStyle(theme.typography.bodySmall)
                    .foregroundStyle(theme.colors.textSubtle)
                    .textSelection(.enabled)
            } label: {
                name(item.name)
            }
            .tint(theme.colors.textSubtlest)
        } else if let link = item.url.flatMap(URL.init(string:)) {
            Link(destination: link) {
                // 접근성 글자 크기에서는 이름이 몇 글자씩 꺾이지 않게 안내를 이름 아래로 내립니다.
                let layout =
                    dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: theme.spacing.inline))
                    : AnyLayout(HStackLayout(spacing: theme.spacing.compact))
                layout {
                    name(item.name)
                    Text(MyText.openSourceExpand)
                        .manyakTextStyle(theme.typography.bodyMedium)
                        .foregroundStyle(theme.colors.textSubtle)
                }
            }
            .accessibilityElement(children: .combine)
        } else {
            name(item.name)
        }
    }

    private func name(_ text: String) -> some View {
        Text(text)
            .manyakTextStyle(theme.typography.bodyMediumStrong)
            .foregroundStyle(theme.colors.text)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// 다른 항목을 펼치면 앞서 펼친 항목은 접힙니다.
    private func isExpanded(_ name: String) -> Binding<Bool> {
        Binding(
            get: { expanded == name },
            set: { expanded = $0 ? name : nil }
        )
    }
}
