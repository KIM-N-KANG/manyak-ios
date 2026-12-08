import SwiftUI

/// 시스템 진행 표시입니다. 색 있는 표면 위에서는 그 표면의 글자 색 토큰을 `tint`로 넘깁니다.
public struct ManyakProgressView: View {
    @Environment(\.manyakTheme) private var theme

    private let controlSize: ControlSize
    private let tint: KeyPath<ManyakColors, Color>

    public init(controlSize: ControlSize = .regular, tint: KeyPath<ManyakColors, Color> = \.progressIndicator) {
        self.controlSize = controlSize
        self.tint = tint
    }

    public var body: some View {
        ProgressView()
            .controlSize(controlSize)
            .tint(theme.colors[keyPath: tint])
    }
}

extension View {
    /// 붙은 뒤 300ms가 지나야 보입니다. 그 안에 끝나 사라지는 로딩 표시는 깜빡이지 않습니다.
    ///
    /// 누른 직후의 반응처럼 늦게 뜨면 무반응으로 보이는 자리에는 쓰지 않습니다.
    public func manyakAppearsAfterDelay() -> some View {
        modifier(AppearsAfterDelay())
    }

    /// 시스템 당겨서 새로고침입니다. 응답이 빨라도 표시자를 최소 300ms 유지합니다.
    ///
    /// 목록이 그려진 상태에만 붙이고 골격, 실패와 빈 상태에는 붙이지 않습니다.
    public func manyakRefreshable(action: @escaping @Sendable () async -> Void) -> some View {
        modifier(MinimumRefresh(action: action))
    }
}

private struct AppearsAfterDelay: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    @State private var isVisible = false

    func body(content: Content) -> some View {
        content
            .opacity(isVisible ? 1 : 0)
            .accessibilityHidden(!isVisible)
            .task {
                try? await Task.sleep(for: .milliseconds(theme.motion.progressAppearDelayMillis))
                isVisible = true
            }
    }
}

private struct MinimumRefresh: ViewModifier {
    @Environment(\.manyakTheme) private var theme

    let action: @Sendable () async -> Void

    func body(content: Content) -> some View {
        let minimum = Duration.milliseconds(theme.motion.refreshMinimumMillis)
        content.refreshable {
            async let shown: Void? = try? Task.sleep(for: minimum)
            await action()
            _ = await shown
        }
    }
}

/// 최초 로딩의 골격입니다. 300ms가 지나야 보이고, 안의 골격 조각이 함께 불투명도 1과 0.5 사이를 오갑니다.
///
/// 동작 줄이기에서는 불투명도 1로 멈춥니다. 골격은 VoiceOver 탐색 대상이 아닙니다.
public struct ManyakSkeleton<Content: View>: View {
    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        content
            .manyakSkeletonPulse()
            .accessibilityHidden(true)
            .manyakAppearsAfterDelay()
    }
}

extension View {
    /// 골격과 같은 맥박으로 불투명도 1과 0.5 사이를 오갑니다. 동작 줄이기에서는 불투명도 1로 멈춥니다.
    public func manyakSkeletonPulse() -> some View {
        modifier(SkeletonPulse())
    }
}

extension View {
    /// 실제 행이나 칸을 자리 표시 값으로 그린 것을 골격으로 바꿉니다. 글자는 줄마다 골격 조각으로 칠하고 배치는 그대로
    /// 두므로 불러온 뒤 내용이 같은 자리에 놓입니다. 누르기와 스크롤은 막습니다.
    ///
    /// 글자가 아닌 그림과 도형은 바꾸지 않습니다. 쓰는 쪽이 자리 표시 값에서 빼거나 골격 조각으로 바꿉니다.
    /// `barColor`는 골격 면 위에 조각을 올려 바탕색과 구분해야 할 때만 줍니다. 기본은 골격 조각 색입니다.
    public func manyakSkeletonPlaceholder(barColor: Color? = nil) -> some View {
        modifier(SkeletonPlaceholder(barColor: barColor))
    }

    /// 실제 부품의 크기는 그대로 두고 그 자리를 골격 조각으로 칠합니다. 배지, 칩, 스위치처럼 바탕이나 그림이 있는
    /// 부품을 골격에 둘 때 씁니다.
    public func manyakSkeletonShape(_ shape: some Shape) -> some View {
        hidden().overlay { ManyakSkeletonBlock(shape: shape) }
    }
}

private struct SkeletonPlaceholder: ViewModifier {
    @Environment(\.manyakTheme) private var theme

    let barColor: Color?

    func body(content: Content) -> some View {
        content
            .textRenderer(SkeletonTextRenderer(color: barColor ?? theme.colors.border))
            // `scrollDisabled`는 내비게이션 막대 아래 목록의 위 여백을 빼 첫 행이 막대 뒤로 올라가므로 터치만 막습니다.
            .allowsHitTesting(false)
    }
}

/// 글리프 대신 줄마다 글자 폭의 pill을 칠합니다. 높이는 줄의 글자 높이에 맞춰 위아래를 조금 비웁니다.
private struct SkeletonTextRenderer: TextRenderer {
    private static let barHeightRatio: CGFloat = 0.55

    let color: Color

    func draw(layout: Text.Layout, in context: inout GraphicsContext) {
        for line in layout {
            let bounds = line.typographicBounds
            let height = (bounds.ascent + bounds.descent) * Self.barHeightRatio
            let rect = CGRect(
                x: bounds.rect.minX,
                y: bounds.rect.midY - height / 2,
                width: bounds.width,
                height: height
            )
            context.fill(Capsule().path(in: rect), with: .color(color))
        }
    }
}

private struct SkeletonPulse: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDimmed = false

    func body(content: Content) -> some View {
        let pulse = Double(theme.motion.skeletonPulseMillis) / 1000
        // 반복 애니메이션을 불투명도에만 겁니다. 화면 전체에 걸면 같은 때 바뀐 목록의 위 여백까지 끝없이 오가며 행이 흔들립니다.
        content
            .animation(.easeInOut(duration: pulse).repeatForever(autoreverses: true)) {
                $0.opacity(isDimmed && !reduceMotion ? 0.5 : 1)
            }
            .onAppear { isDimmed = true }
    }
}

/// 골격 조각 하나입니다. 크기는 쓰는 쪽이 `frame`으로 정합니다. 기본 모양은 pill입니다.
public struct ManyakSkeletonBlock<S: Shape>: View {
    @Environment(\.manyakTheme) private var theme

    private let shape: S

    public init(shape: S) {
        self.shape = shape
    }

    public var body: some View {
        shape.fill(theme.colors.border)
    }
}

extension ManyakSkeletonBlock where S == Capsule {
    public init() {
        self.init(shape: Capsule())
    }
}

/// 시스템 빈 화면 부품(`ContentUnavailableView`)에 글자 토큰을 입힌 상태 화면입니다.
///
/// 남은 영역 가운데에 제목, 설명과 동작을 차례로 둡니다. 아이콘은 두지 않습니다. 빈 목록, 못 찾음, 불러오기 실패처럼
/// 화면이나 영역 전체를 대신하는 자리에 씁니다.
public struct ManyakContentUnavailableView<Actions: View>: View {
    @Environment(\.manyakTheme) private var theme
    // 동작 위 여백을 글자 크기에 맞춰 키웁니다.
    @ScaledMetric(relativeTo: .body) private var actionsGapScale: CGFloat = 1

    private let title: String
    private let description: String?
    private let actions: Actions

    public init(
        _ title: String,
        description: String? = nil,
        @ViewBuilder actions: () -> Actions
    ) {
        self.title = title
        self.description = description
        self.actions = actions()
    }

    public var body: some View {
        // 시스템 부품은 넘쳐도 스스로 스크롤하지 않습니다. 남은 높이에 들어가면 가운데에 두고,
        // 큰 글자나 작은 화면에서 넘칠 때만 스크롤해 동작 버튼에 닿게 합니다.
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
    }

    private var content: some View {
        ContentUnavailableView {
            Text(title)
                .manyakTextStyle(theme.typography.titleLarge)
                .foregroundStyle(theme.colors.text)
        } description: {
            if let description {
                Text(description)
                    .manyakTextStyle(theme.typography.bodyLarge)
                    .foregroundStyle(theme.colors.textSubtle)
            }
        } actions: {
            // 시스템 부품은 설명이 없으면 제목과 동작 사이를 거의 띄우지 않습니다.
            // 설명이 있을 때와 비슷한 간격이 되게 이때만 위 여백을 더합니다.
            actions
                .padding(.top, description == nil ? theme.spacing.section * actionsGapScale : 0)
        }
    }
}

extension ManyakContentUnavailableView where Actions == EmptyView {
    public init(_ title: String, description: String? = nil) {
        self.init(title, description: description) { EmptyView() }
    }
}

/// 최초 로드 실패 자리입니다. 도메인의 실패 문구를 제목으로, 공용 중립 버튼 "다시 시도"를 동작으로 둡니다.
public struct ManyakLoadFailedView: View {
    private let message: String
    private let retryTitle: String?
    private let onRetry: () -> Void

    /// `retryTitle`이 없으면 공용 문구 "다시 시도"를 씁니다.
    public init(message: String, retryTitle: String? = nil, onRetry: @escaping () -> Void) {
        self.message = message
        self.retryTitle = retryTitle
        self.onRetry = onRetry
    }

    public var body: some View {
        ManyakContentUnavailableView(message) {
            ManyakButton(
                retryTitle ?? String(localized: "common_retry", bundle: .module),
                role: .neutral,
                action: onRetry
            )
        }
    }
}

/// 다음 페이지 실패 뒤 목록 아래에 두는 "다시 시도"입니다. 받은 목록은 위에 그대로 둡니다.
public struct ManyakLoadMoreRetry: View {
    @Environment(\.manyakTheme) private var theme

    private let onRetry: () -> Void

    public init(onRetry: @escaping () -> Void) {
        self.onRetry = onRetry
    }

    public var body: some View {
        ManyakTextButton(String(localized: "common_retry", bundle: .module), action: onRetry)
            .frame(maxWidth: .infinity)
            .padding(.vertical, theme.spacing.component)
    }
}
