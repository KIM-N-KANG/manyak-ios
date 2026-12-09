import SwiftUI
import UIKit

/// 세그먼트 칸 하나입니다.
public struct ManyakSegment: Equatable, Sendable {
    public let title: String
    public let isEnabled: Bool
    /// 칸 이름을 위험색으로 그립니다. 입력 오류가 있는 탭에 씁니다.
    public let hasError: Bool
    /// 이름 뒤에 위험색 별표를 붙입니다. 필수 입력이 있는 탭에 씁니다.
    public let isRequired: Bool
    /// VoiceOver가 칸 이름 대신 읽을 문구입니다. 안 읽음처럼 칸 글자에 없는 상태를 함께 읽힐 때 씁니다.
    public let accessibilityLabel: String?

    public init(
        _ title: String,
        isEnabled: Bool = true,
        hasError: Bool = false,
        isRequired: Bool = false,
        accessibilityLabel: String? = nil
    ) {
        self.title = title
        self.isEnabled = isEnabled
        self.hasError = hasError
        self.isRequired = isRequired
        self.accessibilityLabel = accessibilityLabel
    }

    /// 칸에 보이는 글자입니다. 필수 칸은 별표까지입니다.
    var displayTitle: String {
        isRequired ? title + Self.requiredMark : title
    }

    static let requiredMark = " *"
}

/// 화면 안 탭에 쓰는 시스템 세그먼트 컨트롤입니다. 앱의 모든 세그먼트가 이 하나를 써서 높이와 글자가 같습니다.
///
/// 칸이 폭에 다 들어가면 폭을 같게 나눠 채우고, 넘치면 칸마다 글자 폭으로 두고 가로로 넘깁니다.
/// 고른 칸이 바뀌면 누른 경우든 화면이 바꾼 경우든 그 칸이 가운데에 오게 옮깁니다.
/// SwiftUI `Picker(.segmented)`는 높이, 칸 하나의 잠금과 글자색, 칸 위에서 시작한 가로 넘김을 다루지 못해 UIKit 컨트롤을 씁니다.
public struct ManyakSegmentedControl: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.isEnabled) private var isEnabled

    private let segments: [ManyakSegment]
    private let selectedIndex: Int
    private let horizontalInset: CGFloat
    private let onSelect: (Int) -> Void

    /// - Parameters:
    ///   - horizontalInset: 양옆 여백입니다. 넘기는 막대는 이 여백 안에서 시작하고 화면 끝까지 스크롤됩니다.
    public init(
        _ segments: [ManyakSegment],
        selectedIndex: Int,
        horizontalInset: CGFloat = 0,
        onSelect: @escaping (Int) -> Void
    ) {
        self.segments = segments
        self.selectedIndex = selectedIndex
        self.horizontalInset = horizontalInset
        self.onSelect = onSelect
    }

    public var body: some View {
        let font = Self.font(for: dynamicTypeSize)
        let traits = UITraitCollection(userInterfaceStyle: colorScheme == .dark ? .dark : .light)
        SegmentedControlRepresentable(
            segments: segments,
            widths: segments.map { Self.width($0.displayTitle, font: font, padding: theme.spacing.controlHorizontal) },
            style: SegmentStyle(
                font: font,
                errorColor: UIColor(theme.colors.textDanger).resolvedColor(with: traits),
                titleColor: UIColor.label.resolvedColor(with: traits),
                track: UIColor(theme.colors.surface).resolvedColor(with: traits),
                selected: UIColor(theme.colors.segmentSelected).resolvedColor(with: traits)
            ),
            height: max(theme.sizes.segmentedControl, ceil(font.lineHeight) + theme.spacing.compact * 2),
            horizontalInset: horizontalInset,
            isEnabled: isEnabled,
            selectedIndex: selectedIndex,
            onSelect: onSelect
        )
    }

    /// 칸 글자입니다. 시스템 세그먼트와 같은 크기의 시스템 글꼴이고 글자 크기 설정을 따라 커집니다.
    /// 그림으로 그린 칸과 폭을 맞추려고 직접 정합니다. 접근성 크기에서는 한 줄 막대가 화면을 다 차지하지 않게 가장 큰 일반 크기에서 멈춥니다.
    static func font(for dynamicTypeSize: DynamicTypeSize) -> UIFont {
        let size = min(dynamicTypeSize, .xxxLarge)
        return UIFontMetrics(forTextStyle: .footnote).scaledFont(
            for: .systemFont(ofSize: 13, weight: .semibold),
            compatibleWith: UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
        )
    }

    static func width(_ title: String, font: UIFont, padding: CGFloat) -> CGFloat {
        ceil((title as NSString).size(withAttributes: [.font: font]).width) + padding * 2
    }
}

private struct SegmentStyle: Equatable {
    let font: UIFont
    let errorColor: UIColor
    /// 시스템이 켜진 칸 글자에 쓰는 색입니다. 필수 칸 그림의 이름을 옆 글자 칸과 같은 색으로 그립니다.
    let titleColor: UIColor
    /// 트랙 밑에 까는 화면 바탕입니다.
    let track: UIColor
    let selected: UIColor
}

private struct SegmentedControlRepresentable: UIViewRepresentable {
    let segments: [ManyakSegment]
    let widths: [CGFloat]
    let style: SegmentStyle
    let height: CGFloat
    let horizontalInset: CGFloat
    let isEnabled: Bool
    let selectedIndex: Int
    let onSelect: (Int) -> Void

    func makeUIView(context: Context) -> SegmentScrollView {
        let control = ScrollableSegmentedControl(items: segments.map(\.displayTitle))
        control.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .valueChanged)
        return SegmentScrollView(control: control)
    }

    func updateUIView(_ scrollView: SegmentScrollView, context: Context) {
        let control = scrollView.control
        context.coordinator.onSelect = onSelect
        if control.numberOfSegments != segments.count {
            control.removeAllSegments()
            for (index, segment) in segments.enumerated() {
                control.insertSegment(withTitle: segment.displayTitle, at: index, animated: false)
            }
            context.coordinator.rendered = nil
            context.coordinator.revealed = nil
        }
        let rendered = Rendering(segments: segments, style: style, isEnabled: isEnabled)
        if context.coordinator.rendered != rendered {
            // 시스템 트랙과 고른 칸은 반투명이라 상단 막대에 붙으면 뒤로 지나가는 내용이 비칩니다. 트랙 밑에는 화면 바탕을 깔아
            // 시스템이 그 위에 얹는 트랙 색이 바탕 위에서와 같고, 고른 칸은 같은 색의 불투명 색으로 칠합니다.
            control.backgroundColor = style.track
            control.selectedSegmentTintColor = style.selected
            control.setTitleTextAttributes([.font: style.font], for: .normal)
            control.setTitleTextAttributes([.font: style.font], for: .selected)
            for (index, segment) in segments.enumerated() {
                if let image = Self.image(segment, style: style, isEnabled: isEnabled) {
                    control.setImage(image, forSegmentAt: index)
                } else {
                    control.setTitle(segment.title, forSegmentAt: index)
                }
                control.setEnabled(segment.isEnabled, forSegmentAt: index)
            }
            context.coordinator.rendered = rendered
        }
        control.isEnabled = isEnabled
        scrollView.update(widths: widths, height: height, inset: horizontalInset)
        if control.selectedSegmentIndex != selectedIndex { control.selectedSegmentIndex = selectedIndex }
        // 누른 칸은 컨트롤이 먼저 골라 두므로 컨트롤 값이 아니라 마지막으로 옮긴 칸과 비교합니다.
        if context.coordinator.revealed != selectedIndex {
            context.coordinator.revealed = selectedIndex
            scrollView.reveal(selectedIndex, animated: true)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: SegmentScrollView, context: Context) -> CGSize? {
        CGSize(width: proposal.width ?? widths.reduce(horizontalInset * 2, +), height: height)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onSelect: onSelect)
    }

    /// 글자를 그린 칸 그림입니다. 오류 칸은 별표까지 위험색, 켜진 필수 칸은 시스템 글자색 이름에 위험색 별표이고 둘 다 색 그대로
    /// 둡니다. 잠긴 필수 칸과 읽을 문구만 다른 칸은 시스템이 칸 상태의 글자색을 입히는 틀 그림이라 잠기면 별표도 함께 흐려집니다.
    /// 글자로 둘 수 있는 칸은 `nil`입니다.
    private static func image(_ segment: ManyakSegment, style: SegmentStyle, isEnabled: Bool) -> UIImage? {
        guard segment.hasError || segment.isRequired || segment.accessibilityLabel != nil else { return nil }
        let colorsMark = segment.isRequired && !segment.hasError && segment.isEnabled && isEnabled
        let text = NSMutableAttributedString(
            string: segment.displayTitle,
            attributes: [.font: style.font, .foregroundColor: segment.hasError ? style.errorColor : style.titleColor]
        )
        if colorsMark {
            let mark = (segment.displayTitle as NSString).range(of: ManyakSegment.requiredMark, options: .backwards)
            text.addAttribute(.foregroundColor, value: style.errorColor, range: mark)
        }
        let image = UIGraphicsImageRenderer(size: text.size()).image { _ in
            text.draw(at: .zero)
        }
        .withRenderingMode(segment.hasError || colorsMark ? .alwaysOriginal : .alwaysTemplate)
        image.accessibilityLabel = segment.accessibilityLabel ?? segment.displayTitle
        return image
    }

    /// 마지막으로 칸에 그린 내용입니다. 같으면 칸 글자와 그림을 다시 만들지 않습니다.
    struct Rendering: Equatable {
        let segments: [ManyakSegment]
        let style: SegmentStyle
        /// 전체 잠금이 바뀌면 필수 칸 별표의 색이 바뀝니다.
        let isEnabled: Bool
    }

    @MainActor
    final class Coordinator: NSObject {
        var onSelect: (Int) -> Void
        var rendered: Rendering?
        /// 마지막으로 보이게 옮긴 칸입니다.
        var revealed: Int?

        init(onSelect: @escaping (Int) -> Void) {
            self.onSelect = onSelect
        }

        @objc func changed(_ control: UISegmentedControl) {
            onSelect(control.selectedSegmentIndex)
        }
    }
}

/// 칸 위에서 시작한 끌기로 바깥 스크롤이 움직이는 세그먼트 컨트롤입니다.
///
/// 시스템 컨트롤은 칸 위에서 시작한 가로 끌기를 고른 칸 옮기기로 쓰려고 바깥 스크롤의 끌기 인식을 막습니다.
/// 감싼 스크롤의 끌기만 허용해 넘치는 막대가 칸 위에서도 넘어가게 합니다. 끌지 않은 누름은 그대로 칸을 고릅니다.
private final class ScrollableSegmentedControl: UISegmentedControl {
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer.view === superview { return true }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }
}

/// 세그먼트 컨트롤 하나를 담는 가로 스크롤입니다. 칸이 폭에 다 들어가면 넘기지 않고 같은 폭으로 채웁니다.
private final class SegmentScrollView: UIScrollView {
    let control: UISegmentedControl
    private var widths: [CGFloat] = []
    private var height: CGFloat = 0
    private var inset: CGFloat = 0
    /// 폭을 알기 전에 고른 칸입니다. 배치할 때 그 칸이 보이게 옮깁니다.
    private var pendingReveal: Int?

    init(control: UISegmentedControl) {
        self.control = control
        super.init(frame: .zero)
        showsHorizontalScrollIndicator = false
        alwaysBounceVertical = false
        contentInsetAdjustmentBehavior = .never
        addSubview(control)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// 스크롤은 UIControl이 받은 터치를 취소하지 않는 것이 기본입니다. 칸을 잠깐 누른 뒤 끌어도 끄는 순간 스크롤이
    /// 터치를 가져오게 합니다.
    override func touchesShouldCancel(in view: UIView) -> Bool {
        true
    }

    func update(widths: [CGFloat], height: CGFloat, inset: CGFloat) {
        guard widths != self.widths || height != self.height || inset != self.inset else { return }
        self.widths = widths
        self.height = height
        self.inset = inset
        setNeedsLayout()
    }

    /// 칸이 막대 가운데에 오게 옮깁니다. 양 끝 칸은 스크롤 범위 안에서 멈춥니다.
    func reveal(_ index: Int, animated: Bool) {
        guard bounds.width > 0, widths.indices.contains(index) else {
            pendingReveal = index
            return
        }
        guard isScrollable else { return }
        let center = widths[..<index].reduce(0, +) + widths[index] / 2
        let lowest = -contentInset.left
        let highest = max(lowest, contentSize.width + contentInset.right - bounds.width)
        setContentOffset(CGPoint(x: min(max(center - bounds.width / 2, lowest), highest), y: 0), animated: animated)
    }

    private var available: CGFloat {
        bounds.width - inset * 2
    }

    private var isScrollable: Bool {
        widths.reduce(0, +) > available
    }

    /// 칸마다 둘 폭입니다. 0은 시스템이 남은 폭을 칸마다 같게 나눕니다.
    /// 같게 나누면 긴 칸이 잘리는데 글자 폭의 합은 들어가면, 글자 폭에 남은 폭을 똑같이 더합니다.
    private var segmentWidths: [CGFloat] {
        if isScrollable { return widths }
        let longest = widths.max() ?? 0
        if longest * CGFloat(widths.count) <= available { return widths.map { _ in 0 } }
        let extra = (available - widths.reduce(0, +)) / CGFloat(widths.count)
        return widths.map { $0 + extra }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, !widths.isEmpty, control.numberOfSegments == widths.count else { return }
        let scrolls = isScrollable
        for (index, target) in segmentWidths.enumerated() where control.widthForSegment(at: index) != target {
            control.setWidth(target, forSegmentAt: index)
        }
        let size = CGSize(width: scrolls ? widths.reduce(0, +) : available, height: height)
        if control.frame.size != size { control.frame = CGRect(origin: .zero, size: size) }
        if contentSize != size {
            contentSize = size
            // 글자 크기가 바뀌어 막대가 줄면 넘긴 자리가 범위를 벗어나므로 고른 칸으로 다시 맞춥니다.
            pendingReveal = pendingReveal ?? control.selectedSegmentIndex
        }
        let insets = UIEdgeInsets(top: 0, left: inset, bottom: 0, right: inset)
        if contentInset != insets {
            contentInset = insets
            pendingReveal = pendingReveal ?? control.selectedSegmentIndex
        }
        isScrollEnabled = scrolls
        if !scrolls, contentOffset.x != -inset { contentOffset = CGPoint(x: -inset, y: 0) }
        if let index = pendingReveal {
            pendingReveal = nil
            if scrolls { reveal(index, animated: false) }
        }
    }
}
