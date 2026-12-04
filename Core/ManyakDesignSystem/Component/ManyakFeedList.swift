import SwiftUI

extension View {
    /// 공지, 알림함, 이프 내역처럼 시간순으로 쌓이는 목록의 시스템 목록 모양입니다.
    ///
    /// 메일 앱처럼 묶음 없는 `List`(plain)에 화면 바탕을 깝니다. 시트 껍데기 안에서는 시트 바탕을 깝니다.
    /// 행 사이는 위아래 여백으로만 나누고 구분선을 긋지 않습니다. 행 눌림과 밀어서 동작은 시스템 목록이 줍니다.
    public func manyakFeedList() -> some View {
        modifier(FeedList())
    }

    /// 피드 목록의 행 하나입니다. 화면 좌우 여백과 행 위아래 여백을 두고 바탕은 화면 바탕입니다.
    public func manyakFeedRow() -> some View {
        modifier(FeedRow())
    }

    /// 여백, 행 바탕, 구분선 없이 내용이 자리를 정하는 피드 목록 행입니다. 목록 위의 요약 상자처럼 누르는 행이 아닌 곳에 씁니다.
    public func manyakPlainRow() -> some View {
        listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }

    /// 첫 조회 실패와 빈 상태 안내를 `height` 가운데에 두는 피드 목록 행입니다.
    public func manyakStateRow(height: CGFloat) -> some View {
        frame(maxWidth: .infinity, minHeight: height)
            .manyakPlainRow()
    }
}

extension ScrollGeometry {
    /// 상단 막대와 아래 여백을 뺀, 내용이 보이는 높이입니다.
    public var manyakVisibleHeight: CGFloat {
        containerSize.height - contentInsets.top - contentInsets.bottom
    }
}

private struct FeedList: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakIsSheetContent) private var isSheetContent

    func body(content: Content) -> some View {
        content
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(theme.colors.feedSurface(isSheetContent: isSheetContent))
    }
}

private struct FeedRow: ViewModifier {
    @Environment(\.manyakTheme) private var theme
    @Environment(\.manyakIsSheetContent) private var isSheetContent

    func body(content: Content) -> some View {
        let insets = EdgeInsets(
            top: theme.spacing.component,
            leading: theme.spacing.gutter,
            bottom: theme.spacing.component,
            trailing: theme.spacing.gutter
        )
        content
            .listRowInsets(insets)
            .manyakPressableRowBackground(theme.colors.feedSurface(isSheetContent: isSheetContent), outset: insets)
            .listRowSeparator(.hidden)
    }
}

extension ManyakColors {
    /// 시트 안에서는 칠하지 않고 시스템 시트 바탕을 그대로 둡니다.
    fileprivate func feedSurface(isSheetContent: Bool) -> Color {
        isSheetContent ? .clear : surface
    }
}
