import SwiftUI
import UIKit

extension EnvironmentValues {
    /// 메인 셸이 탭 스택마다 내립니다. 화면이 이탈 확인을 기다리는 동안 셸이 그 탭 스택을 되돌리지 않게 합니다.
    @Entry public var manyakExitBlockReporter: ManyakExitBlockReporter?
}

/// 이탈 확인을 기다리는 화면을 셸에 알리는 통로입니다. 같은 화면은 같은 `id`로 켜고 끕니다.
public struct ManyakExitBlockReporter: Sendable {
    private let report: @MainActor @Sendable (_ id: UUID, _ isBlocked: Bool) -> Void

    public init(_ report: @escaping @MainActor @Sendable (_ id: UUID, _ isBlocked: Bool) -> Void) {
        self.report = report
    }

    @MainActor
    func callAsFunction(_ id: UUID, _ isBlocked: Bool) {
        report(id, isBlocked)
    }
}

extension View {
    /// 떠나기 전에 확인이 필요하거나 떠날 수 없는 동안 이 화면이 놓인 스택의 가장자리 밀기와 화면 어디서나 미는
    /// 뒤로가기를 끄고, 셸이 탭 다시 누르기 같은 동작으로 스택을 되돌리지 않게 알립니다.
    ///
    /// 그동안 떠나는 조작은 화면이 그린 버튼만 받으므로 시스템 뒤로 버튼은 화면이 숨기고 대신할 버튼을 둡니다.
    public func manyakBlocksInteractivePop(_ isBlocked: Bool) -> some View {
        modifier(ExitBlock(isBlocked: isBlocked))
    }
}

private struct ExitBlock: ViewModifier {
    @Environment(\.manyakExitBlockReporter) private var reporter
    @State private var id = UUID()

    let isBlocked: Bool

    func body(content: Content) -> some View {
        content
            .background(InteractivePopGuard(isBlocked: isBlocked))
            .onChange(of: isBlocked, initial: true) { _, isBlocked in
                reporter?(id, isBlocked)
            }
            // 위에 쌓인 화면이 닫히거나 떠났던 탭으로 돌아와 다시 보일 때도 지금 상태를 알립니다.
            .onAppear { reporter?(id, isBlocked) }
            .onDisappear { reporter?(id, false) }
    }
}

/// SwiftUI `NavigationStack`은 두 밀어 뒤로가기를 따로 끄는 수식어가 없어 스택을 그리는 UIKit 내비게이션 컨트롤러의
/// 인식기를 직접 끕니다. 같은 스택의 다른 화면에 꺼진 상태가 남지 않도록 사라질 때 다시 켭니다.
private struct InteractivePopGuard: UIViewControllerRepresentable {
    let isBlocked: Bool

    func makeUIViewController(context: Context) -> Controller {
        Controller()
    }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.isBlocked = isBlocked
    }

    final class Controller: UIViewController {
        var isBlocked = false {
            didSet {
                if isVisible { apply(enabled: !isBlocked) }
            }
        }
        private var isVisible = false

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            isVisible = true
            apply(enabled: !isBlocked)
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            isVisible = false
            apply(enabled: true)
        }

        private func apply(enabled: Bool) {
            guard let navigation = navigationController else { return }
            navigation.interactivePopGestureRecognizer?.isEnabled = enabled
            navigation.interactiveContentPopGestureRecognizer?.isEnabled = enabled
        }
    }
}
