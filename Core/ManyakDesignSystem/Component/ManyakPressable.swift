import SwiftUI

/// 카드, 행, 메뉴 항목과 아이콘 버튼의 버튼 스타일입니다. 눌림은 시스템 `.plain` 스타일이 줍니다.
///
/// 앱이 덮개나 축소 같은 눌림 모양을 따로 그리지 않습니다. 누르는 영역은 `shape` 모양이고, 보이는 크기가 44pt보다 작으면
/// 터치 영역만 넓힙니다.
public struct ManyakPressableStyle<S: Shape>: PrimitiveButtonStyle {
    let shape: S

    public func makeBody(configuration: Configuration) -> some View {
        Button(role: configuration.role, action: configuration.trigger) {
            configuration.label
                .contentShape(shape)
                .manyakMinimumTouchTarget()
        }
        .buttonStyle(.plain)
    }
}

extension PrimitiveButtonStyle {
    /// 시스템 눌림을 쓰고 `shape` 모양을 누르는 영역으로 둡니다.
    public static func manyakPressable<S: Shape>(_ shape: S) -> ManyakPressableStyle<S>
    where Self == ManyakPressableStyle<S> {
        ManyakPressableStyle(shape: shape)
    }
}

extension View {
    /// 보이는 크기는 그대로 두고 터치 영역만 최소 터치 영역(44pt)까지 넓힙니다.
    ///
    /// 넓힌 영역은 레이아웃 크기에 더하지 않으므로 인접 조작과 겹치지 않게 간격은 쓰는 쪽이 둡니다.
    public func manyakMinimumTouchTarget() -> some View {
        modifier(MinimumTouchTarget())
    }
}

private struct MinimumTouchTarget: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    @State private var size: CGSize = .zero

    func body(content: Content) -> some View {
        let target = theme.sizes.minimumTouchTarget
        let horizontal = max(0, (target - size.width) / 2)
        let vertical = max(0, (target - size.height) / 2)
        content
            .onGeometryChange(for: CGSize.self) {
                $0.size
            } action: {
                size = $0
            }
            .padding(.horizontal, horizontal)
            .padding(.vertical, vertical)
            .contentShape(Rectangle())
            .padding(.horizontal, -horizontal)
            .padding(.vertical, -vertical)
    }
}
