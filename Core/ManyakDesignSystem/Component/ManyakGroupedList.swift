import SwiftUI

extension View {
    /// 마이, 알림 설정, 오픈소스 고지처럼 설정 앱 모양의 묶음 목록입니다.
    ///
    /// `List`(insetGrouped)에 묶음 바탕(surfaceGrouped)을 깔고 행은 `manyakGroupedRow()`로 묶음 행 바탕을 둡니다.
    /// 행 눌림, 구분선, 섹션 간격은 시스템 목록이 줍니다.
    public func manyakGroupedList() -> some View {
        modifier(GroupedList())
    }

    /// 묶음 목록의 행 하나입니다. 바탕만 묶음 행 색으로 바꾸고 여백과 구분선은 시스템 목록 그대로입니다.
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
        content.listRowBackground(theme.colors.surfaceGroupedRow)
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
