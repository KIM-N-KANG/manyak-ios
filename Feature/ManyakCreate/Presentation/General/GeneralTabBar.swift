import ManyakDesignSystem
import SwiftUI
import UIKit

/// 일반 제작의 일곱 탭입니다. 한 줄 가로 스크롤 안의 시스템 세그먼트 컨트롤이고 필수 탭은 이름 뒤에 ` *`를 붙입니다.
/// 오류가 있는 탭은 이름을 위험색으로 그리고, 고른 탭이 바뀌면 그 칸이 보이게 스크롤합니다.
struct GeneralTabBar: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    let selected: GeneralTab
    let errorTabs: Set<GeneralTab>
    let isEnabled: Bool
    let onSelect: (GeneralTab) -> Void

    var body: some View {
        let tabs = GeneralTab.allCases
        let titles = tabs.map { GeneralText.tab($0) + ($0.hasRequiredField ? " *" : "") }
        let widths = titles.map(GeneralTabSegments.width)
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                GeneralTabSegments(
                    titles: titles,
                    widths: widths,
                    errors: tabs.map(errorTabs.contains),
                    errorColor: errorColor,
                    isEnabled: isEnabled,
                    selectedIndex: selected.rawValue
                ) { onSelect(tabs[$0]) }
                .background(alignment: .leading) {
                    // 세그먼트는 UIKit 컨트롤이라 칸마다 같은 폭의 빈 자리를 깔아 스크롤 기준으로 씁니다.
                    HStack(spacing: 0) {
                        ForEach(tabs, id: \.self) { tab in
                            Color.clear.frame(width: widths[tab.rawValue]).id(tab)
                        }
                    }
                }
                .padding(.horizontal, theme.spacing.gutter)
            }
            .scrollIndicators(.hidden)
            .onChange(of: selected) { _, tab in
                withAnimation { proxy.scrollTo(tab, anchor: .center) }
            }
            .onAppear { proxy.scrollTo(selected, anchor: .center) }
        }
        .padding(.vertical, theme.spacing.compact)
        .background(theme.colors.surface)
    }

    private var errorColor: UIColor {
        UIColor(theme.colors.textDanger).resolvedColor(
            with: UITraitCollection(userInterfaceStyle: colorScheme == .dark ? .dark : .light)
        )
    }
}

/// 칸마다 폭을 정한 시스템 세그먼트 컨트롤입니다. 오류 칸은 위험색 글자 그림으로 바꿉니다.
/// SwiftUI `Picker(.segmented)`는 칸 하나의 글자색을 바꾸지 못해 UIKit 컨트롤을 그대로 씁니다.
private struct GeneralTabSegments: UIViewRepresentable {
    /// 칸 글자입니다. 그림으로 그린 오류 칸과 폭을 맞추려고 시스템 기본 대신 같은 글꼴을 정해 둡니다.
    static let font = UIFont.systemFont(ofSize: 13, weight: .semibold)
    static let segmentPadding: CGFloat = 14

    let titles: [String]
    let widths: [CGFloat]
    let errors: [Bool]
    let errorColor: UIColor
    let isEnabled: Bool
    let selectedIndex: Int
    let onSelect: (Int) -> Void

    static func width(_ title: String) -> CGFloat {
        ceil((title as NSString).size(withAttributes: [.font: font]).width) + segmentPadding * 2
    }

    func makeUIView(context: Context) -> UISegmentedControl {
        let control = UISegmentedControl(items: titles)
        control.setTitleTextAttributes([.font: Self.font], for: .normal)
        control.setTitleTextAttributes([.font: Self.font], for: .selected)
        control.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .valueChanged)
        return control
    }

    func updateUIView(_ control: UISegmentedControl, context: Context) {
        context.coordinator.onSelect = onSelect
        let rendered = context.coordinator.rendered
        let current = GeneralTabRendering(errors: errors, color: errorColor)
        if rendered != current {
            for (index, title) in titles.enumerated() {
                if errors[index] {
                    control.setImage(Self.image(title, color: errorColor), forSegmentAt: index)
                } else {
                    control.setTitle(title, forSegmentAt: index)
                }
            }
            context.coordinator.rendered = current
        }
        for (index, width) in widths.enumerated() where control.widthForSegment(at: index) != width {
            control.setWidth(width, forSegmentAt: index)
        }
        control.isEnabled = isEnabled
        if control.selectedSegmentIndex != selectedIndex { control.selectedSegmentIndex = selectedIndex }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UISegmentedControl, context: Context) -> CGSize? {
        CGSize(width: widths.reduce(0, +), height: uiView.intrinsicContentSize.height)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onSelect: onSelect)
    }

    /// 글자를 그린 그림입니다. 칸 그림은 시스템이 색을 입히지 않도록 원래 색으로 둡니다.
    private static func image(_ title: String, color: UIColor) -> UIImage {
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let text = title as NSString
        let image = UIGraphicsImageRenderer(size: text.size(withAttributes: attributes)).image { _ in
            text.draw(at: .zero, withAttributes: attributes)
        }
        .withRenderingMode(.alwaysOriginal)
        image.accessibilityLabel = title
        return image
    }

    @MainActor
    final class Coordinator: NSObject {
        var onSelect: (Int) -> Void
        var rendered: GeneralTabRendering?

        init(onSelect: @escaping (Int) -> Void) {
            self.onSelect = onSelect
        }

        @objc func changed(_ control: UISegmentedControl) {
            onSelect(control.selectedSegmentIndex)
        }
    }
}

/// 마지막으로 칸에 그린 오류 표시입니다. 같으면 칸 글자와 그림을 다시 만들지 않습니다.
private struct GeneralTabRendering: Equatable {
    let errors: [Bool]
    let color: UIColor
}
