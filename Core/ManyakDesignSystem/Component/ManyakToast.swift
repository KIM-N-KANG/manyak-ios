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

/// 앱 전체의 토스트 하나를 관리합니다. 앱 조립 객체가 한 번 만들어 앱 루트의 `manyakToastOverlay(_:)`에 넘깁니다.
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

    let center: ManyakToastCenter

    var body: some View {
        VStack {
            Spacer(minLength: 0)
            if let toast = center.current {
                Text(toast.message)
                    .manyakTextStyle(theme.typography.bodyMedium)
                    .foregroundStyle(theme.colors.surface)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, theme.spacing.controlVertical)
                    .padding(.horizontal, theme.spacing.controlHorizontal)
                    .background(theme.colors.text, in: theme.shapes.control)
                    .id(toast.id)
                    .transition(
                        .asymmetric(
                            insertion: .opacity.animation(.easeOut(duration: seconds(theme.motion.elementEnterMillis))),
                            removal: .opacity.animation(.easeIn(duration: seconds(theme.motion.elementExitMillis)))
                        )
                    )
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, theme.spacing.gutter)
        .padding(.bottom, theme.spacing.gutter + center.bottomObstruction)
        // 문구는 나타날 때 알림으로 한 번 읽으므로 탐색 대상에 두지 않습니다.
        .accessibilityHidden(true)
    }

    private func seconds(_ millis: Int) -> Double {
        Double(millis) / 1000
    }
}
