import SwiftUI

extension View {
    /// 마이, 알림 설정, 오픈소스 고지처럼 설정 앱 모양의 묶음 목록입니다.
    ///
    /// `List`(insetGrouped)에 묶음 바탕(surfaceGrouped)을 깔고 행은 `manyakGroupedRow()`로 묶음 행 바탕을 둡니다.
    /// 구분선, 섹션 간격은 시스템 목록이 주고 행 눌림은 `manyakPressable`이 줍니다.
    public func manyakGroupedList() -> some View {
        modifier(GroupedList())
    }

    /// 묶음 목록의 행 하나입니다. 바탕만 묶음 행 색으로 바꾸고 여백과 구분선은 시스템 목록 그대로입니다.
    /// 누를 수 있는 행은 버튼에 `.buttonStyle(.manyakPressable(Rectangle()))`를 주면 누르는 동안 행 전체가 어두워집니다.
    public func manyakGroupedRow() -> some View {
        modifier(GroupedRow())
    }

    /// 묶음 목록 안에서 묶음 없이 바탕 위에 그대로 놓는 행입니다(프로필 머리, 푸터). 안쪽 여백은 내용이 직접 둡니다.
    public func manyakGroupedBareRow() -> some View {
        modifier(GroupedBareRow())
    }
}

private struct GroupedList: ViewModifier {
    @Environment(\.manyakTheme) private var theme

    func body(content: Content) -> some View {
        content
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(theme.colors.surfaceGrouped)
    }
}

private struct GroupedRow: ViewModifier {
    @Environment(\.manyakTheme) private var theme

    func body(content: Content) -> some View {
        // 시스템 묶음 행 여백보다 넉넉히 넓힙니다. 행 밖으로 넘친 영역은 그 행이 받지 않으므로 이웃 행과 겹치지 않습니다.
        content.manyakPressableRowBackground(
            theme.colors.surfaceGroupedRow,
            outset: EdgeInsets(
                top: theme.spacing.section,
                leading: theme.spacing.section,
                bottom: theme.spacing.section,
                trailing: theme.spacing.section
            )
        )
    }
}

private struct GroupedBareRow: ViewModifier {
    @Environment(\.manyakTheme) private var theme

    func body(content: Content) -> some View {
        content
            .listRowInsets(EdgeInsets())
            .listRowBackground(theme.colors.surfaceGrouped)
            .listRowSeparator(.hidden)
    }
}

/// 시트처럼 떠 있는 표면 위에서 행을 둥근 상자 하나로 묶습니다. 마이 탭 묶음 목록의 상자와 같은 모양을 목록 밖에서 씁니다.
///
/// 행은 `content`에 차례로 두고 상자가 행 사이에 구분선을 넣습니다. 행 버튼은 `.buttonStyle(.manyakPressable(Rectangle()))`로
/// 누르면 상자 모서리 안에서 그 행만 어두워집니다. 성격이 다른 행(일반 동작과 신고, 삭제)은 상자를 나눠 `spacing`을 둡니다.
public struct ManyakGroupedBox<Content: View>: View {
    @Environment(\.manyakTheme) private var theme

    private let content: Content

    public init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    public var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    if index > 0 {
                        // border는 다크에서 상자 바탕과 같은 색이라 보이지 않아 입력창의 옅은 경계 색을 씁니다.
                        theme.colors.borderInputSubtle
                            .frame(height: theme.sizes.borderWidth)
                            .padding(.leading, theme.spacing.gutter)
                    }
                    row
                }
            }
        }
        .background(theme.colors.backgroundNeutralRaised, in: theme.shapes.control)
        .clipShape(theme.shapes.control)
    }
}
