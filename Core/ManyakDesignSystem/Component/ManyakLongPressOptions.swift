import SwiftUI
import UIKit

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
            .gesture(
                LongPressRecognizer(isEnabled: isEnabled) {
                    openCount += 1
                    open()
                }
            )
            .sensoryFeedback(.impact, trigger: openCount)
    }
}

/// 시스템 길게 누르기 인식기입니다.
///
/// SwiftUI 우선 제스처로 두면 그 제스처가 실패할 때까지 카드 버튼이 터치를 받지 못해 누르는 동안 눌림이 보이지
/// 않습니다. 이 인식기는 카드 버튼과 함께 터치를 받고, 인식되는 순간 같은 행 안의 다른 인식기를 취소해 손을 떼도 카드의
/// 누르기 동작이 실행되지 않게 합니다. 움직이면 실패하므로 스크롤과 밀어서 삭제를 막지 않습니다.
private struct LongPressRecognizer: UIGestureRecognizerRepresentable {
    let isEnabled: Bool
    let onRecognize: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = 0.5
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        recognizer.isEnabled = isEnabled
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        guard recognizer.state == .began else { return }
        context.coordinator.cancelRowGestures()
        onRecognize()
    }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        private var rowGestures: [WeakGesture] = []

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            rowGestures.removeAll()
            return true
        }

        // 함께 받지 않으면 SwiftUI가 이 인식기를 카드 버튼이 실패할 때까지, 곧 손을 뗄 때까지 기다리게 합니다.
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            // 목록 스크롤처럼 행 바깥에 붙은 인식기는 취소 대상에서 뺍니다.
            if let row = gestureRecognizer.view, let other = otherGestureRecognizer.view, other.isDescendant(of: row) {
                rowGestures.append(WeakGesture(otherGestureRecognizer))
            }
            return true
        }

        /// 끄고 다시 켜면 진행 중인 인식이 취소되어 카드 버튼의 누르기가 실행되지 않습니다.
        func cancelRowGestures() {
            for gesture in rowGestures.compactMap(\.value) where gesture.isEnabled {
                gesture.isEnabled = false
                gesture.isEnabled = true
            }
            rowGestures.removeAll()
        }
    }

    private struct WeakGesture {
        weak var value: UIGestureRecognizer?

        init(_ value: UIGestureRecognizer) {
            self.value = value
        }
    }
}
