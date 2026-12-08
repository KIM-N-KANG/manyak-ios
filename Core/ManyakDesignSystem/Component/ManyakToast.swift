import SwiftUI
import UIKit

/// 토스트 표시 시간입니다. 어느 쪽인지는 문구를 정한 도메인이 정합니다.
public enum ManyakToastLength: Sendable {
    /// 2초
    case short
    /// 3.5초
    case long

    var duration: Duration {
        switch self {
        case .short: .seconds(2)
        case .long: .milliseconds(3500)
        }
    }
}

/// 토스트 하나를 관리합니다. 앱 조립 객체가 한 번 만들어 앱 루트의 `manyakToastOverlay(_:)`에 넘기고,
/// 앱 토스트 창보다 위에 있는 별도 창은 자기 인스턴스를 `manyakToastLayer(_:)`에 넘깁니다.
///
/// 한 번에 하나만 보이고 새 토스트가 지금 토스트를 바로 대체합니다. 나타날 때 VoiceOver로 문구를 한 번
/// 알리고 포커스는 옮기지 않습니다.
@MainActor
@Observable
public final class ManyakToastCenter {
    struct Toast: Equatable {
        let id: Int
        let message: String
    }

    private(set) var current: Toast?

    /// 하단 안전 영역 위에서 토스트를 더 띄울 높이입니다. 탭 바가 보이는 동안 셸이 탭 바 높이를 넣습니다.
    public var bottomObstruction: CGFloat = 0

    @ObservationIgnored private var lastID = 0
    @ObservationIgnored private var dismissal: Task<Void, Never>?
    @ObservationIgnored private let sleep: @Sendable (Duration) async throws -> Void

    public convenience init() {
        self.init { try await Task.sleep(for: $0) }
    }

    init(sleep: @escaping @Sendable (Duration) async throws -> Void) {
        self.sleep = sleep
    }

    public func show(_ message: String, length: ManyakToastLength = .short) {
        dismissal?.cancel()
        lastID += 1
        let toast = Toast(id: lastID, message: message)
        current = toast
        AccessibilityNotification.Announcement(message).post()
        dismissal = Task { [sleep] in
            do {
                try await sleep(length.duration)
            } catch {
                return
            }
            if current == toast {
                current = nil
            }
        }
    }

    #if DEBUG
        /// 확인 화면이 캡처하는 동안 사라지지 않게 띄웁니다. 출시 빌드에는 들어가지 않습니다.
        public func showPinned(_ message: String) {
            dismissal?.cancel()
            lastID += 1
            current = Toast(id: lastID, message: message)
        }
    #endif
}

extension EnvironmentValues {
    /// 화면이 Effect를 받아 토스트를 띄울 때 씁니다. 앱 루트의 `manyakToastOverlay(_:)`가 내립니다.
    @Entry public var manyakToast: ManyakToastCenter?
}

extension View {
    /// 앱 루트에 한 번 둡니다. 토스트를 앱 창 위 별도 창에 그려 시트와 전체 화면 덮개 위에도 보이게 하고
    /// 화면 이동과 루트 교체 뒤에도 표시 시간 동안 남깁니다. 토스트는 아래 화면의 터치를 막지 않습니다.
    public func manyakToastOverlay(_ center: ManyakToastCenter) -> some View {
        self
            .background(ToastWindowInstaller(center: center))
            .environment(\.manyakToast, center)
    }

    /// 토스트 창보다 위에 있는 별도 창의 루트에 둡니다. 그 창이 앱 토스트 창을 가리므로 이 창 안의 안내는
    /// 따로 받은 `center`로 이 창 내용 위에 그립니다. 터치는 받지 않습니다.
    public func manyakToastLayer(_ center: ManyakToastCenter) -> some View {
        overlay {
            ToastLayer(center: center).allowsHitTesting(false)
        }
    }
}

private struct ToastWindowInstaller: UIViewRepresentable {
    let center: ManyakToastCenter

    func makeUIView(context: Context) -> ToastAnchorView {
        ToastAnchorView(center: center)
    }

    func updateUIView(_ uiView: ToastAnchorView, context: Context) {}
}

/// 앱 창 안에 놓여 같은 장면에 토스트 창을 만들고 앱 창의 라이트, 다크 모양을 토스트 창에 옮깁니다.
private final class ToastAnchorView: UIView {
    private let toastCenter: ManyakToastCenter
    private var toastWindow: UIWindow?

    init(center: ManyakToastCenter) {
        self.toastCenter = center
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: ToastAnchorView, _) in
            view.toastWindow?.overrideUserInterfaceStyle = view.traitCollection.userInterfaceStyle
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard toastWindow == nil, let scene = window?.windowScene else { return }
        let host = UIHostingController(rootView: ToastLayer(center: toastCenter).manyakTheme())
        host.view.backgroundColor = .clear
        let toastWindow = UIWindow(windowScene: scene)
        toastWindow.windowLevel = .normal + 1
        toastWindow.rootViewController = host
        // 창 전체가 터치를 받지 않아 아래 앱 창이 그대로 받습니다.
        toastWindow.isUserInteractionEnabled = false
        toastWindow.overrideUserInterfaceStyle = traitCollection.userInterfaceStyle
        toastWindow.isHidden = false
        self.toastWindow = toastWindow
    }
}

private struct ToastLayer: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let center: ManyakToastCenter

    var body: some View {
        VStack {
            Spacer(minLength: 0)
            if let toast = center.current {
                Text(toast.message)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.text)
                    .multilineTextAlignment(.center)
                    // 기본 글자 크기에서는 두 줄까지 접습니다. 글자를 키운 사용자에게는 좁은 기기에서 짧은 문구도
                    // 세 줄이 되므로 자르지 않고 모두 보입니다.
                    .lineLimit(dynamicTypeSize > .large ? nil : 2)
                    .padding(.vertical, theme.spacing.component)
                    .padding(.horizontal, theme.spacing.passage)
                    .glassEffect(.regular, in: shape)
                    .id(toast.id)
                    .transition(transition)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.bottom, theme.spacing.gutter + center.bottomObstruction)
        // 문구는 나타날 때 알림으로 한 번 읽으므로 탐색 대상에 두지 않습니다.
        .accessibilityHidden(true)
    }

    /// 두 줄까지는 캡슐입니다. 접근성 크기에서 줄이 늘면 캡슐의 큰 반원이 글자를 가리므로 둥근 사각형으로 바꿉니다.
    private var shape: AnyShape {
        dynamicTypeSize.isAccessibilitySize ? AnyShape(theme.shapes.overlay) : AnyShape(theme.shapes.pill)
    }

    /// 아래에서 살짝 올라오며 나타나고 제자리에서 흐려지며 사라집니다. 동작 줄이기에서는 움직이지 않고 흐려지기만 합니다.
    private var transition: AnyTransition {
        let enter = Animation.smooth(duration: seconds(theme.motion.elementEnterMillis))
        let exit = Animation.easeIn(duration: seconds(theme.motion.elementExitMillis))
        let insertion: AnyTransition =
            reduceMotion ? .opacity : .opacity.combined(with: .offset(y: theme.spacing.section))
        return .asymmetric(insertion: insertion.animation(enter), removal: .opacity.animation(exit))
    }

    private func seconds(_ millis: Int) -> Double {
        Double(millis) / 1000
    }
}
