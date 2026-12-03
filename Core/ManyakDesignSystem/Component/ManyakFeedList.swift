import SwiftUI

extension View {
    /// 공지, 알림함, 이프 내역처럼 시간순으로 쌓이는 목록의 시스템 목록 모양입니다.
    ///
    /// 메일 앱처럼 묶음 없는 `List`(plain)에 화면 바탕을 깝니다. 시트 껍데기 안에서는 시트 바탕을 깝니다.
    /// 행 눌림, 구분선, 밀어서 동작은 시스템 목록이 줍니다.
    public func manyakFeedList() -> some View {
        modifier(FeedList())
    }

    /// 피드 목록의 행 하나입니다. 화면 좌우 여백과 행 위아래 여백을 두고 바탕은 화면 바탕입니다.
    ///
    /// - Parameter separator: 다음 페이지 진행 표시와 다시 시도처럼 행이 아닌 자리는 `.hidden`을 넘깁니다.
    public func manyakFeedRow(separator: Visibility = .automatic) -> some View {
        modifier(FeedRow(separator: separator))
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

    let separator: Visibility

    func body(content: Content) -> some View {
        content
            .listRowInsets(
                EdgeInsets(
                    top: theme.spacing.component,
                    leading: theme.spacing.gutter,
                    bottom: theme.spacing.component,
                    trailing: theme.spacing.gutter
                )
            )
            .listRowBackground(theme.colors.feedSurface(isSheetContent: isSheetContent))
            .listRowSeparator(separator)
    }
}

extension ManyakColors {
    fileprivate func feedSurface(isSheetContent: Bool) -> Color {
        isSheetContent ? surfaceRaised : surface
    }
}
