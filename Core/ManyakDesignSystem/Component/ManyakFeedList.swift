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
    fileprivate func feedSurface(isSheetContent: Bool) -> Color {
        isSheetContent ? surfaceRaised : surface
    }
}
