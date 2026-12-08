import SwiftUI

extension View {
    /// 스크롤 안의 항목이 절반 넘게 1초 동안 보이면 `action`을 부릅니다. 같은 자리에 다른 `id`가 들어오면 다시 셉니다.
    /// 30초 안 재노출의 중복은 부르는 쪽이 거릅니다.
    public func manyakImpression(id: String, perform action: @escaping () -> Void) -> some View {
        modifier(ImpressionTracker(id: id, action: action))
    }
}

private struct ImpressionTracker: ViewModifier {
    let id: String
    let action: () -> Void

    @State private var isVisible = false

    func body(content: Content) -> some View {
        content
            .onScrollVisibilityChange(threshold: 0.5) { isVisible = $0 }
            .task(id: VisibleItem(id: id, isVisible: isVisible)) {
                guard isVisible else { return }
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                action()
            }
    }
}

private struct VisibleItem: Equatable {
    let id: String
    let isVisible: Bool
}
