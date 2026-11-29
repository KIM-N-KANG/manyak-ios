import SwiftUI

/// 눌린 동안 overlayPressed를 요소 모양 전체에 덮는 버튼 스타일입니다. 카드, 행, 메뉴 항목, 글자 버튼과
/// 아이콘 버튼이 씁니다. 채움 버튼은 덮개 대신 배경을 바꾸고, 선택 표시가 반응을 맡는 자리는 쓰지 않습니다.
///
/// 보이는 크기가 44pt보다 작으면 터치 영역만 넓힙니다. 축소나 튕김 같은 다른 눌림 애니메이션은 두지 않습니다.
public struct ManyakPressedOverlayStyle<S: Shape>: ButtonStyle {
    let shape: S

    public func makeBody(configuration: Configuration) -> some View {
        PressedOverlay(shape: shape, isPressed: configuration.isPressed) {
            configuration.label
        }
    }
}

extension ButtonStyle {
    /// 눌린 동안 `shape` 모양으로 overlayPressed를 덮습니다.
    public static func manyakPressedOverlay<S: Shape>(_ shape: S) -> ManyakPressedOverlayStyle<S>
    where Self == ManyakPressedOverlayStyle<S> {
        ManyakPressedOverlayStyle(shape: shape)
    }
}

private struct PressedOverlay<S: Shape, Label: View>: View {
    @Environment(\.manyakTheme) private var theme

    let shape: S
    let isPressed: Bool
    @ViewBuilder let label: Label

    var body: some View {
        label
            .contentShape(shape)
            .overlay {
                if isPressed {
                    shape.fill(theme.colors.overlayPressed)
                }
            }
            .manyakMinimumTouchTarget()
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
