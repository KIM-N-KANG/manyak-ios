import ManyakCommon
import SwiftUI
import UIKit

extension View {
    /// 앱 루트에 한 번 둡니다. 테마 선택을 앱 창 전체에 적용해 시트, 알림창과 전체 화면 덮개가 같은 모양을 따르고
    /// 토스트 창은 앱 창의 모양을 옮겨 받습니다. 시스템 설정을 고르면 기기 모양 변경을 바로 따릅니다.
    func manyakThemeMode(_ themes: any ThemeModeAccess) -> some View {
        background(ThemeModeApplier(themes: themes))
    }
}

private struct ThemeModeApplier: UIViewRepresentable {
    let themes: any ThemeModeAccess

    func makeUIView(context: Context) -> ThemeAnchorView {
        ThemeAnchorView(themes: themes)
    }

    func updateUIView(_ uiView: ThemeAnchorView, context: Context) {}
}

/// 앱 창 안에 놓여 그 창의 라이트, 다크 모양을 정합니다.
///
/// SwiftUI의 `preferredColorScheme`은 값을 `nil`로 되돌려도 창이 시스템 모양으로 돌아오지 않는 경우가 있어
/// 창의 `overrideUserInterfaceStyle`을 직접 바꿉니다.
private final class ThemeAnchorView: UIView {
    private let themes: any ThemeModeAccess
    private var observation: Task<Void, Never>?

    init(themes: any ThemeModeAccess) {
        self.themes = themes
        super.init(frame: .zero)
        isUserInteractionEnabled = false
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
        observation?.cancel()
        observation = nil
        guard let window else { return }
        // 첫 화면이 기기 모양으로 그려졌다가 바뀌지 않도록 구독을 기다리지 않고 먼저 적용합니다.
        window.overrideUserInterfaceStyle = themes.themeMode.interfaceStyle
        observation = Task { [weak window, themes] in
            for await mode in themes.themeModes() {
                window?.overrideUserInterfaceStyle = mode.interfaceStyle
            }
        }
    }
}

extension ThemeMode {
    fileprivate var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }
}
