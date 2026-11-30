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

private struct SkeletonPulse: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isDimmed = false

    func body(content: Content) -> some View {
        content
            .opacity(isDimmed && !reduceMotion ? 0.5 : 1)
            .onAppear {
                let pulse = Double(theme.motion.skeletonPulseMillis) / 1000
                withAnimation(.easeInOut(duration: pulse).repeatForever(autoreverses: true)) {
                    isDimmed = true
                }
            }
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

/// 시스템 빈 화면 부품(`ContentUnavailableView`)에 앱 아이콘과 글자 토큰을 입힌 상태 화면입니다.
///
/// 남은 영역 가운데에 아이콘, 제목, 설명과 동작을 차례로 둡니다. 빈 목록, 못 찾음, 불러오기 실패처럼
/// 화면이나 영역 전체를 대신하는 자리에 씁니다. 아이콘은 장식이라 VoiceOver는 제목, 설명, 동작 순으로 읽습니다.
public struct ManyakContentUnavailableView<Actions: View>: View {
    @Environment(\.manyakTheme) private var theme
    // 시스템 부품의 기호 아이콘처럼 글자 크기 설정에 따라 아이콘도 키웁니다.
    @ScaledMetric(relativeTo: .title) private var iconScale: CGFloat = 1

    private let title: String
    private let icon: ManyakIcon
    private let description: String?
    private let actions: Actions

    public init(
        _ title: String,
        icon: ManyakIcon,
        description: String? = nil,
        @ViewBuilder actions: () -> Actions
    ) {
        self.title = title
        self.icon = icon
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
            Label {
                Text(title)
                    .manyakTextStyle(theme.typography.titleLarge)
                    .foregroundStyle(theme.colors.text)
            } icon: {
                Image(icon)
                    .resizable()
                    .scaledToFit()
                    .frame(width: theme.sizes.stateIcon * iconScale, height: theme.sizes.stateIcon * iconScale)
                    .foregroundStyle(theme.colors.textSubtlest)
            }
        } description: {
            if let description {
                Text(description)
                    .manyakTextStyle(theme.typography.bodyLarge)
                    .foregroundStyle(theme.colors.textSubtle)
            }
        } actions: {
            actions
        }
    }
}

extension ManyakContentUnavailableView where Actions == EmptyView {
    public init(_ title: String, icon: ManyakIcon, description: String? = nil) {
        self.init(title, icon: icon, description: description) { EmptyView() }
    }
}

/// 최초 로드 실패 자리입니다. 도메인의 실패 문구를 제목으로, 중립 버튼 "다시 시도"를 동작으로 둡니다.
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
        ManyakContentUnavailableView(message, icon: .alertTriangle) {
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
