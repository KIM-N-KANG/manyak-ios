import SwiftUI

extension View {
    /// 목록 카드를 길게 누르면 더보기 버튼과 같은 옵션 시트를 엽니다. 시스템 컨텍스트 메뉴 대신 씁니다.
    ///
    /// 길게 누른 뒤 손을 떼도 카드의 누르기 동작은 실행되지 않습니다. 밀어서 삭제와 함께 쓸 수 있습니다.
    ///
    /// - Parameters:
    ///   - isEnabled: 지우는 중인 카드처럼 옵션을 열면 안 되는 동안 `false`입니다.
    ///   - open: 더보기 버튼과 같은 열기 동작입니다.
    public func manyakLongPressOptions(isEnabled: Bool = true, open: @escaping () -> Void) -> some View {
        modifier(LongPressOptions(isEnabled: isEnabled, open: open))
    }
}

private struct LongPressOptions: ViewModifier {
    let isEnabled: Bool
    let open: () -> Void

    @State private var openCount = 0

    func body(content: Content) -> some View {
        content
            .highPriorityGesture(
                LongPressGesture(minimumDuration: 0.5).onEnded { _ in
                    guard isEnabled else { return }
                    openCount += 1
                    open()
                },
                including: isEnabled ? .all : .subviews
            )
            .sensoryFeedback(.impact, trigger: openCount)
    }
}
