import SwiftUI

/// 카드, 행, 메뉴 항목과 아이콘 버튼의 버튼 스타일입니다. 누르는 동안 `shape` 모양 전체에 overlayPressed를 덮습니다.
///
/// 앱의 누를 수 있는 행과 카드는 모두 이 눌림 하나를 씁니다. 시스템 `.plain`은 글자만 흐리게 하고, 시스템 목록의 행
/// 강조는 행 바탕(`listRowBackground`)을 칠한 목록에서 보이지 않았습니다.
///
/// `manyakFeedRow()`나 `manyakGroupedRow()`를 붙인 목록 행 안에서는 덮개를 행 바탕이 그립니다. 그래서 행의 둥근 모서리와
/// 여백까지 함께 어두워지고, 누르는 영역도 행 여백까지 넓힙니다. 보이는 크기가 44pt보다 작으면 터치 영역만 넓힙니다.
public struct ManyakPressableStyle<S: Shape>: ButtonStyle {
    let shape: S

    public func makeBody(configuration: Configuration) -> some View {
        PressableBody(label: configuration.label, isPressed: configuration.isPressed, shape: shape)
    }
}

extension ButtonStyle {
    /// 누르는 동안 `shape` 모양에 눌림 덮개를 덮고 그 모양을 누르는 영역으로 둡니다.
    public static func manyakPressable<S: Shape>(_ shape: S) -> ManyakPressableStyle<S>
    where Self == ManyakPressableStyle<S> {
        ManyakPressableStyle(shape: shape)
    }
}

private struct PressableBody<Label: View, S: Shape>: View {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakRowTouchOutset) private var rowOutset

    let label: Label
    let isPressed: Bool
    let shape: S

    var body: some View {
        if let rowOutset {
            label
                // 행 안의 다른 버튼까지 행 여백만큼 넓히지 않습니다.
                .environment(\.manyakRowTouchOutset, nil)
                .contentShape(shape)
                .manyakExpandedTouchArea(rowOutset)
                .preference(key: RowPressedKey.self, value: isPressed)
        } else {
            label
                .overlay {
                    if isPressed {
                        shape.fill(theme.colors.overlayPressed)
                    }
                }
                .contentShape(shape)
                .manyakMinimumTouchTarget()
        }
    }
}

/// 목록 행 안의 눌림을 행 바탕으로 올립니다.
struct RowPressedKey: PreferenceKey {
    static let defaultValue = false

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

extension EnvironmentValues {
    /// 목록 행 안이면 행 여백입니다. 버튼은 누르는 영역을 이만큼 넓히고 눌림 덮개는 행 바탕이 그립니다.
    @Entry var manyakRowTouchOutset: EdgeInsets?
    /// 목록 행 안이면 행 바탕의 창 좌표입니다. 행 안 드롭다운이 행 상자 바로 아래에 판을 붙일 때 씁니다.
    @Entry var manyakRowFrame: RowFrame?
}

/// 행 바탕이 자기 창 좌표를 적어 두는 곳입니다. 행 바탕(`listRowBackground`)과 행 내용은 서로의 크기를 알 수 없어
/// 바탕이 재고 내용이 읽습니다.
@MainActor @Observable final class RowFrame {
    var frame: CGRect = .zero
}

extension View {
    /// 목록 행 바탕입니다. 행 안 버튼(`manyakPressable`)을 누르는 동안 바탕 위에 눌림 덮개를 덮습니다.
    /// `manyakFeedRow()`, `manyakGroupedRow()`가 쓰고, 행 여백을 직접 정한 목록은 이것을 바로 씁니다.
    ///
    /// - Parameter outset: 행 여백입니다. 행 안 버튼의 누르는 영역을 이만큼 넓혀 행 어디를 눌러도 받게 합니다.
    public func manyakPressableRowBackground(_ color: Color, outset: EdgeInsets) -> some View {
        modifier(PressableRowBackground(color: color, outset: outset))
    }

    /// 보이는 크기는 그대로 두고 터치 영역만 최소 터치 영역(44pt)까지 넓힙니다.
    ///
    /// 넓힌 영역은 레이아웃 크기에 더하지 않으므로 인접 조작과 겹치지 않게 간격은 쓰는 쪽이 둡니다.
    public func manyakMinimumTouchTarget() -> some View {
        modifier(MinimumTouchTarget())
    }

    /// 레이아웃 크기는 그대로 두고 누르는 영역만 `outset`만큼 넓힙니다.
    fileprivate func manyakExpandedTouchArea(_ outset: EdgeInsets) -> some View {
        padding(outset)
            .contentShape(Rectangle())
            .padding(
                EdgeInsets(
                    top: -outset.top,
                    leading: -outset.leading,
                    bottom: -outset.bottom,
                    trailing: -outset.trailing
                )
            )
    }
}

private struct PressableRowBackground: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    @State private var isPressed = false
    @State private var rowFrame = RowFrame()

    let color: Color
    let outset: EdgeInsets

    func body(content: Content) -> some View {
        content
            .environment(\.manyakRowTouchOutset, outset)
            .environment(\.manyakRowFrame, rowFrame)
            .onPreferenceChange(RowPressedKey.self) { isPressed = $0 }
            .listRowBackground(
                color.overlay {
                    if isPressed {
                        theme.colors.overlayPressed
                    }
                }
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .global)
                } action: {
                    rowFrame.frame = $0
                }
            )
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
