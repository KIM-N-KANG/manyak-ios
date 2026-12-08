import ManyakAuth
import ManyakDesignSystem
import SwiftUI
import UIKit

extension View {
    /// 앱 루트에 한 번 둡니다. 필수 업데이트 화면과 권장 업데이트 안내를 앱 창 위 별도 창에 그려
    /// 로그인 여부, 열린 시트, 전체 화면 덮개와 알림창에 상관없이 맨 위에 보이게 합니다.
    ///
    /// - Parameter showsRecommendation: 권장 안내를 띄워도 되는지입니다. 콜드 스타트 스플래시가 걷히기 전에는 미룹니다.
    ///   필수 업데이트 화면은 기다리지 않습니다.
    func appUpdatePrompts(_ gate: AppUpdateGate, showsRecommendation: Bool) -> some View {
        background(AppUpdateWindowInstaller(gate: gate, showsRecommendation: showsRecommendation))
    }
}

private struct AppUpdateWindowInstaller: UIViewRepresentable {
    let gate: AppUpdateGate
    let showsRecommendation: Bool

    func makeUIView(context: Context) -> AppUpdateAnchorView {
        AppUpdateAnchorView(gate: gate)
    }

    func updateUIView(_ uiView: AppUpdateAnchorView, context: Context) {
        uiView.showsRecommendation = showsRecommendation
    }
}

/// 앱 창 안에 놓여 같은 장면에 업데이트 창을 만들고, 띄울 안내가 있을 때만 그 창을 보입니다.
private final class AppUpdateAnchorView: UIView {
    private let gate: AppUpdateGate
    /// 이 창이 앱 토스트 창을 가리므로 필수 화면의 안내는 이 창 안에 띄웁니다.
    private let toast = ManyakToastCenter()
    private var updateWindow: UIWindow?
    private var host: UIHostingController<AppUpdateLayer>?
    private var observation: Task<Void, Never>?

    var showsRecommendation = false {
        didSet {
            if showsRecommendation != oldValue { render() }
        }
    }

    init(gate: AppUpdateGate) {
        self.gate = gate
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (view: AppUpdateAnchorView, _) in
            view.updateWindow?.overrideUserInterfaceStyle = view.traitCollection.userInterfaceStyle
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    isolated deinit {
        observation?.cancel()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard updateWindow == nil, let scene = window?.windowScene else { return }
        let host = UIHostingController(rootView: AppUpdateLayer(gate: gate, toast: toast, prompt: nil))
        host.view.backgroundColor = .clear
        // 보이는 동안 VoiceOver가 아래 앱 창으로 넘어가지 않게 합니다.
        host.view.accessibilityViewIsModal = true
        let updateWindow = UIWindow(windowScene: scene)
        // 토스트 창(normal + 1)보다 위에 둡니다. 필수 업데이트 화면 아래로 토스트가 보이지 않습니다.
        updateWindow.windowLevel = .normal + 2
        updateWindow.rootViewController = host
        updateWindow.overrideUserInterfaceStyle = traitCollection.userInterfaceStyle
        updateWindow.isHidden = true
        (self.updateWindow, self.host) = (updateWindow, host)
        observation = Task { [weak self, gate] in
            for await _ in Observations({ gate.prompt }) {
                self?.render()
            }
        }
    }

    /// 창을 먼저 보인 뒤 안내를 그립니다. 숨긴 창에서는 알림창을 띄울 수 없습니다.
    private func render() {
        guard let updateWindow, let host else { return }
        let shown: AppUpdatePrompt? =
            switch gate.prompt {
            case .required: gate.prompt
            case .recommended where showsRecommendation: gate.prompt
            default: nil
            }
        if shown != nil, updateWindow.isHidden {
            // 앱 창에 열린 키보드가 업데이트 화면의 버튼을 가리지 않게 내립니다.
            window?.endEditing(true)
            updateWindow.makeKeyAndVisible()
        }
        host.rootView = AppUpdateLayer(gate: gate, toast: toast, prompt: shown)
        if shown == nil, !updateWindow.isHidden {
            updateWindow.isHidden = true
            window?.makeKey()
        }
    }
}

/// 업데이트 창의 내용입니다. 필수 업데이트는 화면 전체를 덮고, 권장 업데이트는 시스템 알림창으로 묻습니다.
private struct AppUpdateLayer: View {
    @Environment(\.openURL) private var openURL

    let gate: AppUpdateGate
    let toast: ManyakToastCenter
    let prompt: AppUpdatePrompt?

    var body: some View {
        Group {
            if case .required = prompt {
                RequiredUpdateScreen(isChecking: gate.isChecking) {
                    Task { await update() }
                }
            } else {
                Color.clear
            }
        }
        .manyakToastLayer(toast)
        .background {
            Color.clear
                .alert(
                    String(localized: "app_update_recommended_title"),
                    isPresented: Binding(get: { recommendedURL != nil }, set: { _ in })
                ) {
                    Button(String(localized: "app_update_later"), role: .cancel) { gate.closeRecommendation() }
                    Button(String(localized: "app_update_action")) {
                        if let recommendedURL { openURL(recommendedURL) }
                        gate.closeRecommendation()
                    }
                    .keyboardShortcut(.defaultAction)
                } message: {
                    Text("app_update_recommended_message")
                }
                // 앱 확인 알림창(`manyakConfirmationAlert`)과 같은 이유로 기본 버튼 색을 시스템 강조색으로 되돌립니다.
                .tint(nil)
        }
        .manyakTheme()
    }

    /// 링크를 받지 못했거나 열지 못하면 닫을 수 없는 화면에서 버튼이 반응 없이 끝나지 않게 안내합니다.
    private func update() async {
        switch await gate.requiredUpdateAction() {
        case .openStore(let url):
            openURL(url) { opened in
                if !opened { showStoreUnavailable() }
            }
        case .storeUnavailable: showStoreUnavailable()
        case nil: break
        }
    }

    private func showStoreUnavailable() {
        toast.show(String(localized: "app_update_store_unavailable"), length: .long)
    }

    private var recommendedURL: URL? {
        guard case .recommended(_, let url) = prompt else { return nil }
        return url
    }
}

/// 닫을 수 없는 필수 업데이트 화면입니다. 닫기 버튼이 없고 별도 창이라 밀기나 뒤로가기로 닫히지 않습니다.
struct RequiredUpdateScreen: View {
    @Environment(\.manyakTheme) private var theme

    let isChecking: Bool
    let onUpdate: () -> Void

    var body: some View {
        ManyakContentUnavailableView(
            String(localized: "app_update_required_title"),
            description: String(localized: "app_update_required_message")
        ) {
            ManyakButton(String(localized: "app_update_action"), isInProgress: isChecking, action: onUpdate)
                .accessibilityValue(isChecking ? String(localized: "app_update_checking_store") : "")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(theme.colors.surface)
    }
}

#Preview {
    RequiredUpdateScreen(isChecking: false) {}
        .manyakTheme()
}
